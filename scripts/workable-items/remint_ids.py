#!/usr/bin/env python3
"""remint_ids.py -- land a vehicle's tracker changes onto a target tracker, three-way.

Documentation (section 11.4.18): docs/guides/remint_ids_guide.md. Class inventory behind this
revision: docs/qa/tracker_intake_2026_11_14_v6/class_inventory.md (round 6; the v5 one
is kept beside it).

WHY   Two vehicles that branch from one base both mint ids from the base's maximum, so their ids
      collide when the second lands, and the binary tracker database cannot be merged by git. A
      vehicle also changes items it did not mint (base items). This tool plans a landing from a
      three-way row diff (base B, vehicle V, target T) of every tracker table: it moves the ids the
      vehicle minted to the next free numbers of the target, replays every vehicle change (own items
      and changed base items) through the workable-items engine, and reports a change that both the
      vehicle and the target made as a conflict instead of choosing a side. It never writes a
      tracker database itself (section 11.4.93: the engine is the only writer).

USAGE
  remint_ids.py plan --vehicle-db V --base-db B --target-db T --out PLAN.json [--map-out MAP.tsv]
                     [--prefix CON] [--resolve ID=target|vehicle ...] [--foreign IDS ...]
                     [--repo-root DIR] [--no-fast-forward] [--supersede VID=TID ...]
                     [--annotate-foreign TID[=ID,ID] ...] [--target-own TID[=ID,ID] ...]
                     [--dup-resolution TSV]
      Read-only. Writes the plan (JSON): the sha256 of the three databases, the id map, every base
      item change, every conflict, every refusal and the engine steps. When the target equals the
      base table for table, the plan is FAST-FORWARD (the vehicle database is the landed database)
      unless --no-fast-forward asks for the replay anyway. With --repo-root, a red or green command
      that runs a file which names a moved id is refused (the file would test the wrong item),
      unless the id is foreign: declared by the item's own Foreign line, by --foreign, or by a
      comment line in the file (`# Foreign ids (...): ...`, also `//` and `--`).
      --supersede VID=TID (section 11.4.214, round 9): the vehicle's own item VID is the same defect
      as TID, an item the target added after the base; no row is minted for VID, the map sends VID
      to TID, every reference is rewritten to TID and the vehicle row is kept in the plan
      ("superseded") for audit. REPLAY landings only. Round 10 (R9-7): the claim must be backed: the
      target's TID names VID, or a --dup-resolution row gives the pair SAME-DEFECT; VID=VID is refused
      without that row (a shared number is not a shared defect).
      Cross-references (round 10, R9-5): every id token of a target item the landing leaves as it
      is, that is a vehicle id this landing moves, is flagged by identity, never by absence from the
      target: XREF-SUPERSEDED (the id this landing supersedes onto the item), XREF-AMBIGUOUS (the
      target holds the id as its own item AND the vehicle holds it as another item that moves: the
      number cannot say whose), XREF-REBOUND (the target does not hold it, so after the landing it
      names the vehicle's item). A flagged id is refused until the lander declares it:
      --annotate-foreign TID[=ID,ID]: the ids mean the vehicle's items (the provisional ids of an
      unlanded vehicle); the item's description gains the ANNOTATE_LINE naming them as foreign. The
      bare form covers every flagged id the item's --target-own does not name. Refused on an item the
      landing also replays (the replay writes the vehicle's text).
      --target-own TID[=ID,ID]: the ids mean the target's own items; the text is left as it is. Only
      for XREF-AMBIGUOUS ids; the bare form covers every AMBIGUOUS id of the item.
      A declaration of an id the item does not flag, of both meanings for one id, both bare forms on
      one item, or on an item the target does not hold is refused; a malformed or repeated one is
      BLIND. The plan records every flagged pair ("xref") and the --target-own ids ("target_own").
      --dup-resolution TSV: header vehicle_id<TAB>target_id<TAB>verdict<TAB>reason; one row per
      pair the lint reports as sharing a path (SHARED-PATH: a file of 8 or more characters named in
      the own item's Affected scope section and by an OPEN target item; round 10, R9-6: a pair with
      no row is refused), verdict DISTINCT, DISTINCT-but-similar or UNDECIDED (SAME-DEFECT only for
      a --supersede pair, as its backing); the reason names no id and holds no ';'. The landing
      appends "Landing check (section 11.4.214) against target <sha12>: ..." to the vehicle item's
      Duplicate check line, which the lint reads as naming the target item.
      Exit 0 a plan without conflicts or refusals; 1 conflicts or refusals (the plan is written so
      they can be read; replay refuses it).
  remint_ids.py replay --plan PLAN.json [--apply --engine BIN --db TARGET_COPY]
      Prints the steps (one JSON argv per line, the database as "{DB}"); with --apply runs them on
      TARGET_COPY, from the current directory (the target repository root with the vehicle's files
      in place, because the engine resolves evidence paths from there). Refuses a plan with a
      conflict or a refusal, and a target copy whose sha256 is not the plan's target sha256.
  remint_ids.py verify --plan PLAN.json --vehicle-db V --base-db B --target-db T --db R
                       [--require-segments]
      Read-only oracle, separate from the planner (section 11.4.249): it reads only the plan's map
      and resolutions, recomputes the own set and the base-item changes itself, and compares every
      id token of the landed text with its own expectation (item-wide foreign ids, map, referent
      title). It checks the untouched target rows, every replayed column, the history and the other
      tables. Its control needles run before it reads a database; a needle that fails is BLIND.
      Round 10 (R9-6): it re-applies the planner's duplicate-resolution rules (one shared function,
      dup_rule_errors) to the plan's rows, recomputes every SHARED-PATH pair and every cross-
      reference the target's text needs declared, and checks every --supersede is backed, so a
      hand-edited plan fails.
  remint_ids.py rewrite --map MAP.tsv [--write --target-db T] [--foreign IDS] [--own IDS] FILE...
      Rewrites moved ids in text files (dry run by default). A file's "Foreign ids" lines declare ids
      of another tracker, which are not rewritten anywhere in that file. With --target-db, an id the
      map moves that the target also holds is refused as ambiguous unless --own or --foreign
      declares it (IDS: comma list, ranges P-a..P-b allowed).
  remint_ids.py refs --map MAP.tsv --repo-root DIR
      Lists every tracked text file that names a moved id, with its class: EVIDENCE (under docs/qa/:
      captured evidence, never rewritten), DATABASE (never rewritten; the plan replays it) or LIVE
      (rewrite it). The mechanical file list of the guide. Every git call runs with the
      repository-locating GIT_* variables removed (round 10, R9-9; the file also clears them when it
      starts), so a directory that is no repository, or the subdirectory of one, is BLIND (exit 3),
      never the repository an ambient GIT_DIR names.

RANGES  `P-a..P-b` and `P-a–P-b` (en dash) are rewritten as one token. Every other way of writing
      two ids as a range (spaced dashes, `...`, `…`, em dash, a spaced hyphen, `P-a-P-b`, `to`,
      `through`, `thru`, `till`, `until`, `between P-a and P-b`) is checked by the same rules and its
      ids are then rewritten one by one. A range that holds a moved id is rewritten only when every
      id in it is moved, none is foreign, and the new ids are again ascending and contiguous; a
      reverse range, a short form `P-a..b`, a partly moved or mixed range is refused. Ranges are
      checked by counting, never expanded, so `P-1..P-90000000` costs nothing. Ids are ASCII digits;
      a moved id written with other digits (fullwidth, Arabic-Indic) is refused, never left as is.
MERGE  A base item both sides changed is merged per unit: each update column, each state block
      (its columns and its updated_at/updated_by stamps together) and the lifecycle (status,
      location, obsolete_details). A unit only the vehicle changed lands from the vehicle; a unit
      only the target changed keeps the target's value and text, never rewritten through the map;
      a unit both changed the same way is left as the target has it; a unit both changed in
      different ways, or a lifecycle change on one side with any change on the other, is a
      conflict that --resolve decides (=target keeps the whole target item, =vehicle takes the
      vehicle's value for the conflicting units and keeps the target's other changes). A state
      block whose content both sides changed to the same values, with different stamps, cannot be
      resolved =vehicle: replaying the same content changes nothing and the engine stamps a block
      only when its content changes, so the plan refuses it and names =target. A vehicle that
      removed a base item's obsolete_details row is refused: no engine command removes one.
BODY  body_md is derived, and the steps write it in two ways (round 6, R5-1). A step RE-RENDERS
      it from the engine template, dropping every authored line, when it passes --description or
      closes the item; every other step edits only ENGINE SLOTS (the item's heading, the Status,
      Reproduction, Investigation, Reopened-Details (with its attribution bullets) and
      Obsolete-Details lines, the trailing newline). So --description is passed only when the
      vehicle changed the description, and a re-render on an item whose body the target changed
      outside the slots is a conflict (the re-render would drop the target's text). verify
      compares the body every time: with the vehicle's body when the target left the item and its
      body alone, otherwise with the target's body outside the slots (no re-render) or with the
      vehicle's body outside the slots and the template meta lines (re-render), and checks the
      heading against the landed title and the Status line against the landed status.
DATABASES  Every database is opened read-only by its path (URI-quoted, so `?` and `#` are file name
      characters), and a database with a non-empty -wal sidecar is refused (the sha256 of the main
      file would not describe what sqlite reads).
NOT CARRIED  The vehicle's history rows (the engine writes new ones on replay, M-14), created_at
      (the replay time for own items; the engine's close rewrites it for a base item it closes, a
      known engine defect tracked in the tracker, see the guide) and last_modified. verify reports these as KNOWN, never as a pass.
EXIT  0 done; 1 a refusal, a conflict or a verify mismatch; 2 usage; 3 BLIND (a database, file or
      plan that cannot be read or does not have the expected shape, a non-UTF-8 file, a failed
      control needle).
EVIDENCE CLASS  gate-logic (section 11.4.289): the tests drive the real engine on fixture copies.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import argparse
import bisect
import hashlib
import json
import os
import os as _ge_os
import re
import sqlite3
import subprocess
import sys
import urllib.parse

for _ge_v in [
    "GIT_DIR",
    "GIT_WORK_TREE",
    "GIT_INDEX_FILE",
    "GIT_PREFIX",
    "GIT_COMMON_DIR",
    "GIT_OBJECT_DIRECTORY",
    "GIT_ALTERNATE_OBJECT_DIRECTORIES",
    "GIT_NAMESPACE",
    "GIT_SHALLOW_FILE",
    "GIT_GRAFT_FILE",
    "GIT_REPLACE_REF_BASE",
    "GIT_NO_REPLACE_OBJECTS",
    "GIT_QUARANTINE_PATH",
    "GIT_INTERNAL_SUPER_PREFIX",
]:
    _ge_os.environ.pop(_ge_v, None)

# round 10 (R9-9): the repository-locating GIT_* variables (the list of CL_GIT_SCRUB_VARS in
# scripts/lib/constitution_layout.sh); every git call of this file also gets an environment without them
GIT_SCRUB_VARS = [
    "GIT_DIR",
    "GIT_WORK_TREE",
    "GIT_INDEX_FILE",
    "GIT_PREFIX",
    "GIT_COMMON_DIR",
    "GIT_OBJECT_DIRECTORY",
    "GIT_ALTERNATE_OBJECT_DIRECTORIES",
    "GIT_NAMESPACE",
    "GIT_SHALLOW_FILE",
    "GIT_GRAFT_FILE",
    "GIT_REPLACE_REF_BASE",
    "GIT_NO_REPLACE_OBJECTS",
    "GIT_QUARANTINE_PATH",
    "GIT_INTERNAL_SUPER_PREFIX",
]


def git_env():
    """The environment of every git subprocess: the current one without a repository-locating GIT_*."""
    return {k: v for k, v in os.environ.items() if k not in GIT_SCRUB_VARS}


PLAN_SCHEMA = "remint_ids.plan/7"
# round 9 (F2): the line --annotate-foreign appends to a target item whose own text names an id the target
# does not hold and the landing mints for another item (the provisional id of an unlanded vehicle); verify
# carries its own copy of this text (V_ANNOTATE) and recomputes the ids, so a changed constant is caught
ANNOTATE_LINE = (
    "Foreign ids (provisional ids of an unlanded vehicle, named before this landing; not the items "
    "that hold these numbers after it): "
)
DUP_VERDICTS = ("DISTINCT", "DISTINCT-but-similar", "UNDECIDED")
DUP_HEADER = "vehicle_id\ttarget_id\tverdict\treason"
DUP_LINE = re.compile(r"^Duplicate check \(section 11\.4\.214\):", re.MULTILINE)
DUP_LINE_FULL = re.compile(r"^Duplicate check \(section 11\.4\.214\):.*$", re.MULTILINE)
# round 10 (R9-6): the SHARED-PATH rule of scripts/workable-items/intake_lint.py, which the landed result
# is linted with: a file (basename of 8 characters or more) named in an item's Affected-scope section and
# named by an OPEN target item that the item's Duplicate check line does not name
PATH_IN_SCOPE = re.compile(
    r"(?<![\w.-])((?:[\w.-]+/)*[\w.-]+\.(?:sh|py|go|tsv|yaml|yml|json))\b"
)
SCOPE_SECTION = re.compile(
    r"^\*\*Affected scope / file-scope manifest:\*\*\n(.*?)(?:\n\n|\Z)",
    re.DOTALL | re.MULTILINE,
)
DECL_SPEC = re.compile(r"([A-Z]+-[0-9]+)(?:=([A-Z]+-[0-9]+(?:,[A-Z]+-[0-9]+)*))?")
KNOWN_TABLES = {
    "items",
    "item_history",
    "sqlite_sequence",
    "obsolete_details",
    "operator_block_details",
    "firebase_metadata",
    "logic_groups",
    "doc_segments",
    "test_diary",
    "repro_gate_exemptions",
    "meta",
}
ITEM_COLUMNS = [
    "atm_id",
    "type",
    "status",
    "severity",
    "title",
    "description",
    "forensic_anchor",
    "closure_criteria",
    "composes_with",
    "destination",
    "logic_group",
    "created_by",
    "assigned_to",
    "current_location",
    "body_md",
    "representation",
    "closure_date",
    "round",
    "commit_ref",
    "parent_atm_id",
    "session_ref",
    "reproduction_state",
    "reproduction_surface",
    "reproduction_evidence",
    "reproduction_red_cmd",
    "reproduction_green_cmd",
    "reproduction_env",
    "reproduction_signature",
    "reproduction_blocker",
    "reproduction_updated_at",
    "reproduction_updated_by",
    "investigation_state",
    "investigation_root_cause",
    "investigation_evidence",
    "investigation_updated_at",
    "investigation_updated_by",
    "created_at",
    "last_modified",
]
UPDATE_COLS = ["type", "severity", "title", "description", "created_by", "assigned_to"]
REPRO = [
    "reproduction_state",
    "reproduction_surface",
    "reproduction_evidence",
    "reproduction_red_cmd",
    "reproduction_green_cmd",
    "reproduction_env",
    "reproduction_signature",
    "reproduction_blocker",
]
INV = ["investigation_state", "investigation_root_cause", "investigation_evidence"]
BLOCKS = [("reproduction", REPRO), ("investigation", INV)]
STAMPS = {n: [n + "_updated_at", n + "_updated_by"] for n, _ in BLOCKS}
LIFECYCLE = ["status", "current_location"]
REFUSED_COLS = [
    "forensic_anchor",
    "closure_criteria",
    "composes_with",
    "destination",
    "logic_group",
    "parent_atm_id",
    "session_ref",
    "closure_date",
    "round",
    "commit_ref",
    "representation",
]
TEXT_REWRITE = [
    "title",
    "description",
    "reproduction_red_cmd",
    "reproduction_green_cmd",
    "reproduction_env",
    "reproduction_signature",
    "reproduction_blocker",
    "investigation_root_cause",
]
OTHER_TABLES = [
    "operator_block_details",
    "firebase_metadata",
    "logic_groups",
    "test_diary",
    "repro_gate_exemptions",
]
CLOSE_STATUS = {
    "Fixed": "fixed",
    "Implemented": "implemented",
    "Completed": "completed",
    "Obsolete": "obsolete",
}
CLOSURE_EVENTS = set(CLOSE_STATUS)
FOREIGN_LINE = re.compile(r"^Foreign ids\b[^:\n]*:(.*)$", re.MULTILINE)
# inside a script a declaration can only live in a comment: `# Foreign ids (...): ...` (also `//` and `--`)
SCRIPT_FOREIGN_LINE = re.compile(
    r"^[ \t]*(?:#|//|--)[ \t]*(Foreign ids\b[^:\n]*:.*)$", re.MULTILINE
)
SCRIPT_ARG = re.compile(r"[\w./-]+\.(?:sh|py|bash)\b")


class Refusal(Exception):
    pass


class Blind(Exception):
    pass


def num(iid):
    return int(iid.rsplit("-", 1)[1])


def id_key(iid):
    """Sort key for any item id: prefix, then number; an id without a number sorts by its text."""
    p_, _, n_ = iid.rpartition("-")
    return (p_, int(n_) if n_.isdigit() else -1, iid)


def parse_supersede(specs):
    """--supersede VEHICLE_ID=TARGET_ID ...: a vehicle item the target already holds (the same defect,
    filed on the target meanwhile). The id lands on the target's item: no row is minted for it and every
    vehicle reference to it is rewritten to the target's id (section 11.4.214: a report lands on the
    existing item)."""
    out = []
    for spec in specs:
        mm = re.fullmatch(r"([A-Z]+-[0-9]+)=([A-Z]+-[0-9]+)", spec)
        if not mm:
            raise Blind(f"--supersede {spec!r}: want VEHICLE_ID=TARGET_ID")
        out.append((mm.group(1), mm.group(2)))
    return out


def read_dup_resolution(path):
    """--dup-resolution FILE: rows (line, vehicle_id, target_id, verdict, reason), the duplicate checks the
    lander made at landing time against target items the vehicle never saw (round 9, F3)."""
    try:
        with open(path, encoding="utf-8") as h:
            lines = h.read().splitlines()
    except (OSError, UnicodeDecodeError) as e:
        raise Blind(f"--dup-resolution {path}: unreadable: {e}")
    if not lines or lines[0] != DUP_HEADER:
        raise Blind(
            f"--dup-resolution {path}: no 'vehicle_id<TAB>target_id<TAB>verdict<TAB>reason' header"
        )
    rows = []
    for n, line in enumerate(lines[1:], 2):
        if not line:
            continue
        f = line.split("\t")
        if len(f) != 4:
            raise Blind(
                f"--dup-resolution {path} line {n}: want four TAB-separated fields"
            )
        rows.append((n, f[0], f[1], f[2], f[3]))
    return rows


def landing_check(rows, target_sha):
    """The text appended to an own item's Duplicate check line for its landing-time rows."""
    return "Landing check (section 11.4.214) against target {}: {}.".format(
        target_sha[:12], "; ".join(f"{t}: {v}, {r}" for t, v, r in rows)
    )


def parse_decl(opt, specs):
    """--annotate-foreign / --target-own TID or TID=ID[,ID] (round 10, R9-5): {TID: set of ids, or None for
    every flagged id of the item that the other option does not name}."""
    out = {}
    for spec in specs:
        mm = DECL_SPEC.fullmatch(spec)
        if not mm:
            raise Blind(f"{opt} {spec!r}: want TARGET_ID or TARGET_ID=ID[,ID]")
        if mm.group(1) in out:
            raise Blind(f"{opt} {mm.group(1)}: given twice")
        out[mm.group(1)] = None if mm.group(2) is None else set(mm.group(2).split(","))
    return out


def dup_rule_errors(rows, target_ids, minted_own, sup, dup_line_count, target_text):
    """The duplicate-resolution rules, ONE function for the planner (each error a refusal) and for verify
    (each error a mismatch), so a hand-edited plan meets the same rules as a made one (round 10, R9-6).
    rows: (tag, vehicle_id, target_id, verdict, reason). SAME-DEFECT is legal only for a pair --supersede
    lands (the superseded item has no row a landing check could go on); every other verdict needs an own
    item this landing mints. target_text(tid): the target item's text columns joined ("" when the target
    holds no single row of tid). Round 11 (review r10, RM-a): the supersede backing is checked here too, so
    plan and verify cannot read it differently: a --supersede VID=TID is backed by a SAME-DEFECT row for the
    pair, or, when VID differs from TID, by the target's TID naming VID."""
    errs, seen = [], {}
    for tag, vid, tid, verdict, reason in rows:
        if verdict == "SAME-DEFECT":
            if sup.get(vid) != tid:
                errs.append(
                    tag
                    + f"SAME-DEFECT lands through --supersede {vid}={tid}, not as a landing check"
                )
                continue
        elif verdict not in DUP_VERDICTS:
            errs.append(
                tag
                + "verdict {!r} is outside {}".format(
                    verdict, ", ".join(DUP_VERDICTS + ("SAME-DEFECT",))
                )
            )
            continue
        if tid not in target_ids:
            errs.append(tag + f"the target holds no {tid}")
        elif verdict != "SAME-DEFECT" and vid not in minted_own:
            errs.append(tag + f"{vid} is not an own item minted by this landing")
        elif not reason.strip() or ";" in reason or "\n" in reason:
            errs.append(tag + "the reason is empty or holds a semicolon")
        elif re.search(r"(?<![\w-])[A-Z]+-[0-9]+\b", reason):
            errs.append(
                tag
                + "the reason names an id; name the item by its words, the target id is the row's"
            )
        elif (vid, tid) in seen:
            errs.append(tag + f"{vid} and {tid} given twice ({seen[(vid, tid)]})")
        elif verdict != "SAME-DEFECT" and dup_line_count(vid) != 1:
            errs.append(tag + f"{vid} has no Duplicate check line, or more than one")
        else:
            seen[(vid, tid)] = tag.strip(": ")
    same = {
        (vid, tid)
        for _, vid, tid, verdict, _ in rows
        if verdict == "SAME-DEFECT" and sup.get(vid) == tid
    }
    for vid, tid in sorted(sup.items()):
        if (vid, tid) in same:
            continue
        if vid == tid:
            errs.append(
                f"--supersede {vid}={tid}: nothing records that the two are one defect: a shared number is not a "
                f"shared defect (the target's item calling itself {tid} says nothing), and no --dup-resolution "
                "row gives the pair SAME-DEFECT"
            )
        elif not re.search(
            r"(?<![\w-])" + re.escape(vid) + r"\b(?!-)", target_text(tid)
        ):
            errs.append(
                f"--supersede {vid}={tid}: nothing records that the two are one defect: the target's {tid} does not "
                f"name {vid}, and no --dup-resolution row gives the pair SAME-DEFECT"
            )
    return errs


def shared_path_pairs(V, T, own, m, sup, prefix):
    """(vehicle_id, target_id, basename) for every own item this landing mints that names a file an OPEN
    target item names too, and whose Duplicate check line (after the map) does not name that target item:
    the pairs the landed result's SHARED-PATH lint reports unless a --dup-resolution row (or the item's
    --supersede) decides them (round 10, R9-6)."""
    tok = re.compile(r"(?<![\w-])" + re.escape(prefix) + r"-[0-9]+\b")
    opens = [
        (tid, T[tid][0])
        for tid in sorted(T, key=id_key)
        if len(T[tid]) == 1 and str(T[tid][0]["current_location"] or "") == "Issues"
    ]
    out = []
    for vid in own:
        if vid in sup or len(V.get(vid, [])) != 1:
            continue
        d = str(V[vid][0]["description"] or "")
        sc = SCOPE_SECTION.search(d)
        names = {
            p.rsplit("/", 1)[-1]
            for p in PATH_IN_SCOPE.findall(sc.group(1) if sc else "")
        }
        names = {n for n in names if len(n) >= 8}
        if not names:
            continue
        dl = DUP_LINE_FULL.search(d)
        named = (
            {
                m.get(x.group(0), x.group(0)) if x.group(0) in own else x.group(0)
                for x in tok.finditer(dl.group(0))
            }
            if dl
            else set()
        )
        for tid, t in opens:
            if tid in named:
                continue
            text = str(t["title"] or "") + "\n" + str(t["description"] or "")
            hit = sorted(
                n
                for n in names
                if re.search(r"(?<![\w.-])" + re.escape(n) + r"(?![\w-])", text)
            )
            if hit:
                out.append((vid, tid, hit[0]))
    return out


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def ro(path):
    if not os.path.isfile(path):
        raise Blind(f"database not found: {path}")
    wal = path + "-wal"
    if os.path.isfile(wal) and os.path.getsize(wal) > 0:
        raise Refusal(
            f"{path} has a non-empty -wal sidecar; checkpoint it first (its sha256 would not describe the "
            "pages sqlite reads)"
        )
    try:
        # the path is quoted: `?` and `#` in a file name are not URI syntax (round 4, R4-9)
        c = sqlite3.connect(
            f"file:{urllib.parse.quote(os.path.abspath(path))}?mode=ro", uri=True
        )
        c.row_factory = sqlite3.Row
        c.execute("select count(*) from items").fetchone()
        return c
    except sqlite3.Error as e:
        raise Blind(f"database unreadable: {path}: {e}")


def check_schema(c, path):
    tables = {
        r[0] for r in c.execute("select name from sqlite_master where type='table'")
    }
    if tables != KNOWN_TABLES:
        raise Blind(
            f"{path}: tables differ from the known set (no landing rule for them): extra {sorted(tables - KNOWN_TABLES)}, missing {sorted(KNOWN_TABLES - tables)}"
        )
    cols = [r[1] for r in c.execute("pragma table_info(items)")]
    if cols != ITEM_COLUMNS:
        raise Blind(
            f"{path}: items columns differ from the known set: {sorted(set(cols) ^ set(ITEM_COLUMNS))}"
        )


def schema_version(c):
    r = c.execute("select value from meta where key='schema_version'").fetchone()
    return r[0] if r else None


def rows_by_id(c):
    out = {}
    for r in c.execute("select * from items"):
        out.setdefault(r["atm_id"], []).append(dict(r))
    return out


def table_rows(c, t):
    return sorted(tuple(r) for r in c.execute(f"select * from {t}"))


def history(c):
    return {r["id"]: dict(r) for r in c.execute("select * from item_history")}


def obsolete(c):
    return {r["atm_id"]: dict(r) for r in c.execute("select * from obsolete_details")}


# ---------------------------------------------------------------- producer: text rewriting


class Foreign:
    """Ids of another tracker: single numbers and closed intervals, never expanded."""

    def __init__(self):
        self.nums, self.spans = set(), []

    def add_text(self, text, prefix):
        p = re.escape(prefix)
        for fl in FOREIGN_LINE.finditer(text or ""):
            body = fl.group(1)
            for r in re.finditer(
                r"(?<![\w-])" + p + r"-([0-9]+)(?:\.\.|–)(?:" + p + r"-)?([0-9]+)\b",
                body,
            ):
                lo, hi = int(r.group(1)), int(r.group(2))
                self.spans.append((min(lo, hi), max(lo, hi)))
            for t in re.finditer(r"(?<![\w-])" + p + r"-([0-9]+)\b", body):
                self.nums.add(int(t.group(1)))

    def add_ids(self, spec, prefix):
        for part in (x.strip() for x in spec.split(",")):
            if not part:
                continue
            m = re.fullmatch(
                re.escape(prefix)
                + r"-([0-9]+)(?:\.\.(?:"
                + re.escape(prefix)
                + r"-)?([0-9]+))?",
                part,
            )
            if not m:
                raise Blind(
                    f"cannot read id list item {part!r} (want {prefix}-N or {prefix}-a..{prefix}-b)"
                )
            lo = int(m.group(1))
            hi = int(m.group(2)) if m.group(2) else lo
            self.spans.append((min(lo, hi), max(lo, hi)))

    def has(self, n):
        return n in self.nums or any(lo <= n <= hi for lo, hi in self.spans)

    def any_in(self, lo, hi):
        return any(lo <= n <= hi for n in self.nums) or any(
            not (h < lo or item > hi) for item, h in self.spans
        )


# Ids are ASCII digits ([0-9]): Python's \d also matches fullwidth and other Unicode digits, and int()
# reads them, so a \d reading would treat `P-５` as `P-5` (round 4, R4-5).
DASHES = "\u2010\u2011\u2012\u2013\u2014\u2015\u2212\u2e3a\u2e3b\ufe58\ufe63\uff0d"


def id_patterns(prefix):
    p = re.escape(prefix)
    rng = re.compile(
        r"(?<![\w-])(" + p + r"-([0-9]+))(\.\.|–)(" + p + r"-)?([0-9]+)\b(?![-\w])"
    )
    tok = re.compile(r"(?<![\w-])" + p + r"-([0-9]+)\b(?!-)")
    return rng, tok


def loose_patterns(prefix):
    """Every other way to write two ids as a range (round 4, R4-4). Groups as in rng: 1 the first id,
    2 its digits, 3 the connector, 4 the second id's prefix, 5 its digits. `and` is a connector only
    after `between` (a plain `P-a and P-b` is a list)."""
    p = re.escape(prefix)
    tail = r"(" + p + r"-)?([0-9]+)\b(?![-\w])"
    loose = re.compile(
        r"(?<![\w-])("
        + p
        + r"-([0-9]+))(\s*(?:\.{2,3}|…|[~\u301c"
        + DASHES
        + r"])\s*|\s+-{1,2}\s+|-(?="
        + p
        + r"-)|\s+(?i:to|through|thru|till|until)\s+)"
        + tail
    )
    between = re.compile(
        r"(?<![\w-])(?i:between)\s+(" + p + r"-([0-9]+))(\s+(?i:and)\s+)" + tail
    )
    uni = re.compile(
        r"(?<![\w-])" + p + r"-(\d+)"
    )  # Unicode digits on purpose: finds the non-ASCII ones
    return loose, between, uni


def in_path(line, pos, end):
    """True when line[pos:end] is part of a path: a slash just before or after it, or an extension after it."""
    before = line[pos - 1] if pos > 0 else ""
    after = line[end : end + 2]
    # bool() keeps the documented True/False return: re.match returns a Match, not True
    return bool(before == "/" or after[:1] == "/" or re.match(r"\.\w", after))


class Rewriter:
    def __init__(self, m, prefix, ambiguous=frozenset()):
        self.m, self.prefix = m, prefix
        self.by_num = {num(k): k for k in m}
        self.own_sorted = sorted(self.by_num)
        self.rng, self.tok = id_patterns(prefix)
        self.loose, self.between, self.uni = loose_patterns(prefix)
        self.ambiguous = (
            ambiguous  # moved ids that need a declaration (rewrite --target-db)
        )

    def moved_in(self, lo, hi, foreign):
        a, b = (
            bisect.bisect_left(self.own_sorted, lo),
            bisect.bisect_right(self.own_sorted, hi),
        )
        return [n for n in self.own_sorted[a:b] if not foreign.has(n)]

    def text(self, text, foreign, where):
        if not text:
            return text, 0
        count = 0
        out = []
        for line in text.split("\n"):
            if FOREIGN_LINE.match(line):
                out.append(line)
                continue
            self._checks(line, foreign, where)
            parts, last = [], 0
            for r in self.rng.finditer(line):
                chunk, n = self._tokens(
                    line[last : r.start()], foreign, where, line, last
                )
                parts.append(chunk)
                count += n
                rs, n = self._range(r, foreign, where)
                if n and in_path(line, r.start(), r.end()):
                    raise Refusal(
                        f"{where}: moved range {r.group(0)} is part of a path; a path is never rewritten"
                    )
                parts.append(rs)
                count += n
                last = r.end()
            chunk, n = self._tokens(line[last:], foreign, where, line, last)
            parts.append(chunk)
            count += n
            out.append("".join(parts))
        return "\n".join(out), count

    def keep(self, text, foreign, where):
        """A vehicle value the landing passes as written (a path, a name, a vocabulary word, a date): it must
        not name an id the map moves, since nothing rewrites it. text() raises the refusal for a moved id in
        a path; any other moved id it would rewrite is refused here (round 5, found by the branch sweep: an
        evidence path naming a moved own id passed the plan and only verify failed)."""
        _, n = self.text(text, foreign, where)
        if n:
            raise Refusal(
                f"{where}: {text!r} names an id the map moves, in a value that is never rewritten; rename it or "
                "declare the id foreign"
            )
        return text

    def _checks(self, line, foreign, where):
        """Refusals that do not depend on how the line is rewritten: a moved id in non-ASCII digits, and
        every pair of ids written as a range, read pair by pair with overlap, so the second id of a range
        can start the next one. The tight `..` and en dash forms are checked here too, although text()
        rewrites them as rng tokens: rng.finditer does not overlap, so in `P-1..P-2..P-3` it never sees
        the pair `P-2..P-3` (round 5, found by the branch sweep: the chain was rewritten while its second
        pair was partly moved). _check is idempotent, so a pair checked here and again in _range raises
        the same refusal or none."""
        for u in self.uni.finditer(line):
            d = u.group(1)
            if d.isascii():
                continue
            n = int(d)
            if n in self.by_num and not foreign.has(n):
                raise Refusal(
                    f"{where}: {u.group(0)} writes moved {self.by_num[n]} with non-ASCII digits"
                )
        for rx in (self.loose, self.between):
            pos = 0
            while True:
                r = rx.search(line, pos)
                if not r:
                    break
                pos = r.end(3)  # the second id can start the next range
                if r.group(3) == "-":
                    lo, hi = int(r.group(2)), int(r.group(5))
                    if self.moved_in(min(lo, hi), max(lo, hi), foreign):
                        raise Refusal(
                            f"{where}: range {r.group(0)} joins its ids with a hyphen, which is never rewritten; write "
                            "the range with `..`"
                        )
                    continue
                self._check(r, foreign, where)

    def _range(self, r, foreign, where):
        moved = self._check(r, foreign, where)
        if not moved:
            return r.group(0), 0
        a = min(int(r.group(2)), int(r.group(5)))
        b = max(int(r.group(2)), int(r.group(5)))
        return f"{self.m[self.by_num[a]]}{r.group(3)}{self.m[self.by_num[b]]}", 1

    def _check(self, r, foreign, where):
        """The rules every range obeys; returns the moved ids it holds (empty: none, nothing to do)."""
        lo, hi = int(r.group(2)), int(r.group(5))
        a, b = min(lo, hi), max(lo, hi)
        moved = self.moved_in(a, b, foreign)
        if not moved:
            return moved
        if r.group(4) is None:
            raise Refusal(
                f"{where}: short-form range {r.group(0)} holds a moved id; write both ends in full"
            )
        if lo > hi:
            raise Refusal(f"{where}: reverse range {r.group(0)} holds a moved id")
        if foreign.any_in(a, b):
            raise Refusal(f"{where}: range {r.group(0)} mixes foreign and moved ids")
        if len(moved) != b - a + 1:
            raise Refusal(
                f"{where}: range {r.group(0)} is partly moved ({len(moved)} of {b - a + 1} ids)"
            )
        for n in moved:
            k = self.by_num[n]
            if k in self.ambiguous:
                raise Refusal(
                    f"{where}: {k} in range {r.group(0)} is also a target id; declare it with --own or --foreign"
                )
        if (
            self.by_num[a] != r.group(1)
            or self.by_num[b] != f"{self.prefix}-{r.group(5)}"
        ):
            raise Refusal(
                f"{where}: range {r.group(0)} is written with a different zero padding than the moved ids"
            )
        new = [num(self.m[self.by_num[n]]) for n in moved]
        if new != list(range(new[0], new[0] + len(new))):
            raise Refusal(
                f"{where}: range {r.group(0)} maps to ids that are not contiguous"
            )
        return moved

    def _tokens(self, s, foreign, where, line, offset):
        count = 0

        def sub(t):
            nonlocal count
            n = int(t.group(1))
            if n not in self.by_num or foreign.has(n):
                return t.group(0)
            k = self.by_num[n]
            if t.group(0) != k:
                raise Refusal(
                    f"{where}: {t.group(0)} names moved {k} with a different zero padding"
                )
            if in_path(line, offset + t.start(), offset + t.end()):
                raise Refusal(
                    f"{where}: moved id {k} is part of a path; a path is never rewritten"
                )
            if k in self.ambiguous:
                raise Refusal(
                    f"{where}: {k} is moved but the target also holds {k}; declare it with --own or --foreign"
                )
            count += 1
            return self.m[k]

        return self.tok.sub(sub, s), count


def item_foreign(versions, prefix, extra):
    f = Foreign()
    for spec in extra:
        f.add_ids(spec, prefix)
    for row in versions:
        for col in TEXT_REWRITE + ["body_md"]:
            f.add_text(row.get(col) or "", prefix)
    return f


# ---------------------------------------------------------------- planner


def read_map(path):
    try:
        with open(path, encoding="utf-8") as h:
            lines = h.read().splitlines()
    except (OSError, UnicodeDecodeError) as e:
        raise Blind(f"map unreadable: {e}")
    if not lines or lines[0] != "old\tnew":
        raise Blind(f"map has no `old<TAB>new` header: {path}")
    m = {}
    for n, line in enumerate(lines[1:], 2):
        f = line.split("\t")
        if (
            len(f) != 2
            or not re.fullmatch(r"[A-Z]+-[0-9]+", f[0])
            or not re.fullmatch(r"[A-Z]+-[0-9]+", f[1])
        ):
            raise Blind(f"map line {n} does not parse: {line!r}")
        if f[0] in m:
            raise Blind(f"map names {f[0]} twice")
        m[f[0]] = f[1]
    return check_map(m)


def check_map(m):
    if not m:
        raise Blind("map is empty")
    if len(set(m.values())) != len(m):
        raise Blind("map gives two old ids one new id")
    prefixes = {k.rsplit("-", 1)[0] for k in m} | {
        v.rsplit("-", 1)[0] for v in m.values()
    }
    if len(prefixes) != 1:
        raise Blind("map mixes prefixes: {}".format(",".join(sorted(prefixes))))
    return m, prefixes.pop()


def norm(v):
    return "" if v is None else v


def changed(a, b, cols):
    return [c for c in cols if norm(a.get(c)) != norm(b.get(c))]


def status_word(s):
    return norm(s).split(" ")[0]


SLOT_PREFIXES = (
    "**Status:**",
    "**Reproduction:**",
    "**Investigation:**",
    "**Reopened-Details:**",
    "**Obsolete-Details:**",
)
TEMPLATE_PREFIXES = (
    "**Type:**",
    "**Severity:**",
    "**Created-By:**",
    "**Assigned-To:**",
    "**Evidence:**",
)
REOPEN_BULLET = re.compile(r"^- \*\*(?:By|On|Reason|Evidence):\*\*")


def body_lines(body):
    """body_md as lines, with the trailing newline the engine adds to every body it stores."""
    b = norm(body)
    if b and not b.endswith("\n"):
        b += "\n"
    return b.split("\n")


def is_slot(line, iid, template=False):
    """True for a line an engine step writes without re-rendering (an engine slot); with template, also
    the meta lines of the engine's body template, which a re-render fills from the landed columns."""
    if line.startswith((f"## {iid} — ", f"## {iid}. ")):
        return True
    if line.startswith(SLOT_PREFIXES) or REOPEN_BULLET.match(line):
        return True
    return template and line.startswith(TEMPLATE_PREFIXES)


def unslotted(body, iid, template=False):
    """The lines of body that are not engine slots, in order: the text a slot edit must keep."""
    return [x for x in body_lines(body) if not is_slot(x, iid, template)]


def closure_evidence(rows):
    """The evidence of the latest `close` row (empty reason) among rows; else of the latest closure row."""
    cl = [
        h
        for h in rows
        if h["event_type"] in CLOSURE_EVENTS and norm(h["evidence_path"])
    ]
    plain = [h for h in cl if not norm(h["reason"])]
    pick = plain or cl
    return pick[-1]["evidence_path"] if pick else None


def lifecycle_steps(iid, frm, to, v_od, new_hist, rewr, foreign, label, refuse):
    """Steps that move item iid from state frm=(status, location) to the vehicle state."""
    steps = []
    fs, fl = frm
    ts, tl = norm(to["status"]), norm(to["current_location"])
    f_term, t_term = status_word(fs) in CLOSE_STATUS, status_word(ts) in CLOSE_STATUS

    def close():
        """Append the close step; return the status word it closes with, or None after a refusal."""
        ev = closure_evidence(new_hist)
        if not ev:
            refuse(
                f"{label}: the vehicle closed it but has no new closure history row with evidence to replay"
            )
            return None
        word = status_word(ts) if t_term else None
        if word is None:
            cl = [h for h in new_hist if h["event_type"] in CLOSURE_EVENTS]
            word = cl[-1]["event_type"] if cl else None
        if word not in CLOSE_STATUS:
            refuse(f"{label}: no closure kind to replay")
            return None
        ev = rewr.keep(ev, foreign, f"{label} closure evidence")
        steps.append(
            (
                "close",
                [
                    "close",
                    iid,
                    "--db",
                    "{DB}",
                    "--status=" + CLOSE_STATUS[word],
                    "--evidence=" + ev,
                ],
            )
        )
        return word

    def obs(status):
        """The vehicle's obsolete_details row, written while the item's status is `status`. The engine
        writes the row only on an Obsolete item, so every lifecycle path places it where the item is
        Obsolete (round 4: a reopened own item lost its row because the reopen path never wrote it)."""
        if v_od is None or status is None:
            return
        if status_word(status) != "Obsolete":
            refuse(
                f"{label}: the vehicle's obsolete_details row cannot be replayed on a {status!r} item (the engine writes it "
                "only on an Obsolete item)"
            )
            return
        sup = norm(v_od["superseding_item"]) or "none"
        sup, _ = rewr.text(sup, foreign, f"{label} obsolete_details.superseding_item")
        kept = {
            c: rewr.keep(norm(v_od[c]), foreign, f"{label} obsolete_details.{c}")
            for c in ("since", "reason", "triple_check_evidence")
        }
        steps.append(
            (
                "obsolete-details",
                [
                    "obsolete-details",
                    iid,
                    "--db",
                    "{DB}",
                    "--since=" + kept["since"],
                    "--reason=" + kept["reason"],
                    "--superseding=" + sup,
                    "--evidence=" + kept["triple_check_evidence"],
                ],
            )
        )

    def reopen():
        ro_rows = [h for h in new_hist if h["event_type"] == "Reopened"]
        if not ro_rows:
            refuse(
                f"{label}: the vehicle reopened it but has no new Reopened history row"
            )
            return
        h = {
            c: rewr.keep(norm(ro_rows[-1][c]), foreign, f"{label} Reopened row {c}")
            for c in ("reason", "by", "on_date", "evidence_path")
        }
        argv = [
            "reopen",
            "--id=" + iid,
            "--db",
            "{DB}",
            "--why=" + h["reason"],
            "--who=" + (h["by"] or "AI"),
            "--when=" + h["on_date"],
            "--incident=" + h["evidence_path"],
        ]
        if tl == "Fixed":
            argv.append("--location=Fixed")
        steps.append(("reopen", argv))

    if (fs, fl) == (ts, tl) or (
        t_term and f_term and status_word(fs) == status_word(ts) and fl == tl
    ):
        obs(
            fs
        )  # the lifecycle is unchanged; a changed obsolete_details row is still replayed
    elif t_term and not f_term:
        obs(ts if close() else None)
    elif ts == "Reopened" and f_term:
        obs(fs)
        reopen()
    elif ts == "Reopened" and not f_term:
        obs(close())
        reopen()
    elif not t_term and not f_term and fl == tl:
        ts = rewr.keep(ts, foreign, f"{label} status")
        steps.append(
            (
                "update-status",
                [
                    "update",
                    "--id=" + iid,
                    "--db",
                    "{DB}",
                    "--location=" + fl,
                    "--status=" + ts,
                ],
            )
        )
        obs(
            ts
        )  # refuses: the engine has no path to an obsolete_details row on an open item
    else:
        refuse(f"{label}: no engine path from {fs!r} in {fl} to {ts!r} in {tl}")
    return steps


def block_steps(iid, loc, row, cols, rewr, foreign, label, prefix_name):
    state = norm(row[cols[0]])
    by, at = (
        norm(row[prefix_name + "_updated_by"]),
        norm(row[prefix_name + "_updated_at"]),
    )
    argv = ["update", "--id=" + iid, "--db", "{DB}", "--location=" + loc]
    if state in ("", "UNSET"):
        argv.append("--{}=UNSET".format(cols[0].replace("_", "-")))
    else:
        for c in cols:
            val = norm(row[c])
            if c in TEXT_REWRITE:
                val, _ = rewr.text(val, foreign, f"{label} {c}")
            else:
                val = rewr.keep(val, foreign, f"{label} {c}")
            argv.append("--{}={}".format(c.replace("_", "-"), val))
    # the stamp is always passed: the engine stores an empty --states-updated-at as NULL, as the vehicle has it,
    # and an omitted one as the time of the replay (round 5, found by the branch sweep: `if at:` dropped an
    # empty stamp, so the landed block carried the replay's time); the author is the vehicle's, which the
    # engine requires with every state flag (an UNSET block clears it, so the fallback name never lands)
    argv.append(
        "--states-updated-by="
        + (
            rewr.keep(by, foreign, f"{label} {prefix_name}_updated_by")
            or "remint_ids.py"
        )
    )
    argv.append(
        "--states-updated-at="
        + rewr.keep(at, foreign, f"{label} {prefix_name}_updated_at")
    )
    return ("update-" + prefix_name, argv)


def scripts_naming_moved(cmd, repo_root, m, prefix, foreign):
    """Files a red/green command runs that name an id the map moves to another number (M-9 class).

    `foreign` is the item's own foreign set (its Foreign lines and --foreign): the same declarations the
    rewrite honours on the item's text also cover the scripts it runs (round 4)."""
    moving = {k for k, v in m.items() if k != v}
    _, tok = id_patterns(prefix)
    hits = []
    for path in SCRIPT_ARG.findall(cmd or ""):
        full = os.path.join(repo_root, path)
        if not os.path.isfile(full):
            continue
        try:
            with open(full, encoding="utf-8") as h:
                text = h.read()
        except (OSError, UnicodeDecodeError) as e:
            raise Blind(f"cannot read {full}: {e}")
        fo = Foreign()
        fo.add_text(text, prefix)
        fo.add_text(
            "\n".join(x.group(1) for x in SCRIPT_FOREIGN_LINE.finditer(text)), prefix
        )
        moved = [
            t.group(0)
            for t in tok.finditer(text)
            if t.group(0) in moving
            and not fo.has(int(t.group(1)))
            and not foreign.has(int(t.group(1)))
        ]
        if moved:
            hits.append("{} names {}".format(path, ",".join(sorted(set(moved)))))
    return hits


def make_plan(a):
    paths = {"vehicle": a.vehicle_db, "base": a.base_db, "target": a.target_db}
    con = {k: ro(p) for k, p in paths.items()}
    for k, c in con.items():
        check_schema(c, paths[k])
    sv = {k: schema_version(c) for k, c in con.items()}
    if len(set(sv.values())) != 1 or None in sv.values():
        raise Blind(f"schema_version differs or is missing: {sv}")
    V, B, T = (rows_by_id(con[k]) for k in ("vehicle", "base", "target"))
    prefix = a.prefix
    rx = re.compile(re.escape(prefix) + r"-[0-9]+")
    rx_uni = re.compile(re.escape(prefix) + r"-\d+")
    refusals, conflicts, notes, base_changes, merges = [], [], [], [], []
    refuse = refusals.append

    new_ids = sorted(set(V) - set(B))
    for i in new_ids:
        if not rx.fullmatch(i):
            refuse(
                f"{i}: a new vehicle id with non-ASCII digits"
                if rx_uni.fullmatch(i)
                else f"{i}: a new vehicle id outside the {prefix} prefix"
            )
    own = sorted((i for i in new_ids if rx.fullmatch(i)), key=num)
    for i in sorted(set(B) - set(V)):
        refuse(f"{i}: the vehicle deleted a base item")

    tables = {k: {t: table_rows(c, t) for t in OTHER_TABLES} for k, c in con.items()}
    hist = {k: history(c) for k, c in con.items()}
    obs = {k: obsolete(c) for k, c in con.items()}
    fast_forward = all(
        table_rows(con["target"], t) == table_rows(con["base"], t) for t in KNOWN_TABLES
    )

    for t in OTHER_TABLES:
        if tables["vehicle"][t] != tables["base"][t]:
            refuse(
                f"table {t}: the vehicle changed it; the landing has no replay rule for it"
            )
    seg_non_item = "select * from doc_segments where kind <> 'item' order by id"
    if [tuple(r) for r in con["vehicle"].execute(seg_non_item)] != [
        tuple(r) for r in con["base"].execute(seg_non_item)
    ]:
        refuse(
            "doc_segments: the vehicle changed a segment that is not an item segment"
        )
    for hid, h in hist["base"].items():
        if hist["vehicle"].get(hid) != h:
            refuse(
                f"item_history row {hid} ({h['atm_id']}): the vehicle rewrote or deleted a base history row"
            )

    sup_specs = parse_supersede(a.supersede)
    sup = {}
    if fast_forward and not a.no_fast_forward:
        m = {i: i for i in own}
        mode = "FAST-FORWARD"
        if sup_specs:
            refuse(
                "--supersede needs a REPLAY landing: the target is the base, so it added no item to land on"
            )
    else:
        mode = "REPLAY"
        # round 9 (F2): a superseded vehicle id lands on the target's item; only the others are minted
        onto = {}
        for vid, tid in sup_specs:
            tag = f"--supersede {vid}={tid}: "
            if vid not in own:
                refuse(tag + f"{vid} is not an id the vehicle minted")
            elif tid not in T:
                refuse(tag + f"the target holds no {tid}")
            elif tid in B:
                refuse(tag + f"{tid} is a base item, not one the target added")
            elif vid in sup:
                refuse(tag + f"{vid} is given twice")
            else:
                onto.setdefault(tid, []).append(vid)
                sup[vid] = tid
        for tid, vids in sorted(onto.items()):
            if len(vids) > 1:
                refuse(
                    "--supersede {}: two vehicle ids land on {}".format(
                        ", ".join(f"{v}={tid}" for v in vids), tid
                    )
                )
        minted = [o for o in own if o not in sup]
        if not own:
            m = {}
        else:
            if not any(rx.fullmatch(i) for i in T):
                raise Blind(
                    f"the target holds no {prefix} id: the next free number cannot be known"
                )
            width = len(own[0].rsplit("-", 1)[1])
            start = max(num(i) for i in T if rx.fullmatch(i)) + 1
            m = {o: f"{prefix}-{start + k:0{width}d}" for k, o in enumerate(minted)}
            stay = set(V) - set(own)
            for old, new in m.items():
                if new in T:
                    refuse(f"new id {new} already exists in the target")
                if new in stay:
                    refuse(f"new id {new} is an item of the vehicle that is not moved")
            m.update(sup)

    resolutions = {}
    for spec in a.resolve:
        mm = re.fullmatch(r"([A-Z]+-[0-9]+)=(target|vehicle)", spec)
        if not mm:
            raise Blind(f"--resolve {spec!r}: want ID=target or ID=vehicle")
        resolutions[mm.group(1)] = mm.group(2)

    # round 6 (R5-2): only an id that actually moves is the rewriter's business; under FAST-FORWARD (and any
    # identity pair) nothing is rewritten, so a path or a base text naming such an id is not refused
    rewr = Rewriter({o: n for o, n in m.items() if o != n}, prefix)
    steps = []

    def one_row(db, i):
        r = db.get(i, [])
        if len(r) != 1:
            refuse(f"{i}: {len(r)} rows (one expected)")
            return None
        return r[0]

    for i in sorted(
        set(B) & set(V),
        key=lambda x: (x.rsplit("-", 1)[0], num(x) if rx.fullmatch(x) else 0, x),
    ):
        if V[i] == B[i] and obs["vehicle"].get(i) == obs["base"].get(i):
            continue
        b, v = one_row(B, i), one_row(V, i)
        if b is None or v is None:
            continue
        vb_od, bb_od = obs["vehicle"].get(i), obs["base"].get(i)
        dv = changed(v, b, UPDATE_COLS + REPRO + INV + LIFECYCLE + REFUSED_COLS)
        if vb_od != bb_od:
            dv.append("obsolete_details")
        if bb_od is not None and vb_od is None:
            # round 5: no engine command removes an obsolete_details row, so the removal had no step and the
            # landing kept the row (found while killing the final sweep's check_od survivors)
            refuse(
                f"{i}: the vehicle removed the obsolete_details row; no engine command removes one"
            )
        stamp_only = [
            n
            for n, cols in BLOCKS
            if not changed(v, b, cols)
            and changed(v, b, [n + "_updated_at", n + "_updated_by"])
        ]
        for n in stamp_only:
            refuse(
                f"{i}: only the {n} stamp changed; the engine stamps a block only when its content changes"
            )
        if not dv:
            if norm(v["body_md"]) != norm(b["body_md"]):
                refuse(
                    f"{i}: body_md changed with no column change (not replayable through the engine)"
                )
            if norm(v["created_at"]) != norm(b["created_at"]):
                notes.append(
                    f"{i}: created_at differs from the base with no other change; not carried"
                )
            if (
                not stamp_only
                and norm(v["body_md"]) == norm(b["body_md"])
                and norm(v["created_at"]) == norm(b["created_at"])
            ):
                notes.append(
                    f"{i}: only last_modified differs from the base; nothing to replay"
                )
            continue
        for c in dv:
            if c in REFUSED_COLS:
                refuse(f"{i}: the vehicle changed {c}, which has no replay rule")
        new_hist = [
            h
            for hid, h in sorted(hist["vehicle"].items())
            if h["atm_id"] == i and hid not in hist["base"]
        ]
        foreign = item_foreign([v, b], prefix, a.foreign)
        for col in TEXT_REWRITE:
            for t in rewr.tok.finditer(norm(b[col])):
                if int(t.group(1)) in rewr.by_num and not foreign.has(int(t.group(1))):
                    refuse(
                        f"{i}: the base text of {col} already names {t.group(0)}, an id the vehicle minted later (ambiguous)"
                    )
        if i not in T:
            conflicts.append(
                "{}: the target deleted the item; the vehicle changed {}".format(
                    i, ",".join(dv)
                )
            )
            continue
        t = one_row(T, i)
        if t is None:
            continue
        tb_od = obs["target"].get(i)
        dt = changed(t, b, UPDATE_COLS + REPRO + INV + LIFECYCLE + REFUSED_COLS)
        for (
            n,
            cols,
        ) in (
            BLOCKS
        ):  # a stamp the target changed alone is still a change of its block (R4-1b)
            if not changed(t, b, cols):
                dt += changed(t, b, STAMPS[n])
        if tb_od != bb_od:
            dt.append("obsolete_details")
        label = f"base {i}"

        def vland(
            c, v=v, foreign=foreign, label=label
        ):  # bound at definition (B023): this item's row, its foreign set and its label
            """The value the vehicle's change lands as: its text through the map, other columns as they are."""
            if c in TEXT_REWRITE:
                return rewr.text(norm(v[c]), foreign, f"{label} {c}")[0]
            return rewr.keep(norm(v[c]), foreign, f"{label} {c}")

        # per-unit three-way merge (round 4, R4-1): a unit is a column, a state block (its columns and its
        # stamps) or the lifecycle; only a unit the vehicle changed is written, and target text is never
        # run through the map
        clash, same = [], []
        for c in UPDATE_COLS + LIFECYCLE + REFUSED_COLS:
            if (
                c in dv and c in dt
            ):  # vland keeps a non-text column as written (round 5: one rule, no branch)
                (same if vland(c) == norm(t[c]) else clash).append(c)
        if "obsolete_details" in dv and "obsolete_details" in dt:
            (same if vb_od == tb_od else clash).append("obsolete_details")
        v_blocks = [n for n, cols in BLOCKS if changed(v, b, cols)]
        t_blocks = [n for n, cols in BLOCKS if changed(t, b, cols + STAMPS[n])]
        for n, cols in BLOCKS:
            if n in v_blocks and n in t_blocks:
                converged = all(vland(c) == norm(t[c]) for c in cols) and not changed(
                    v, t, STAMPS[n]
                )
                (same if converged else clash).append(f"the {n} block")
        life_v = any(c in dv for c in LIFECYCLE + ["obsolete_details"])
        life_t = any(c in dt for c in LIFECYCLE + ["obsolete_details"])
        res = resolutions.get(i)
        entry = {
            "id": i,
            "vehicle_changed": dv,
            "target_changed": dt,
            "resolution": res or "",
        }
        base_changes.append(entry)
        if clash or (dt and life_v) or (dv and life_t):
            why = (
                "both changed {}".format(",".join(clash))
                if clash
                else "a lifecycle change on one side and a change on the other"
            )
            if res is None:
                conflicts.append(
                    "{}: {} (vehicle {}; target {}); --resolve {}=target or =vehicle decides".format(
                        i, why, ",".join(dv), ",".join(dt), i
                    )
                )
                continue
        elif dt:
            merges.append(
                "{}: vehicle {}, target {} ({})".format(
                    i,
                    ",".join(dv),
                    ",".join(dt),
                    "the same change on both sides: " + ",".join(same)
                    if same
                    else "disjoint columns",
                )
            )
        if res == "vehicle":
            # a block whose content both sides changed to the same values, with other stamps, cannot land the
            # vehicle's stamps: replaying the same content changes nothing, and the engine stamps a block only
            # when its content changes (found by verify in round 5)
            stuck = [
                n
                for n, cols in BLOCKS
                if f"the {n} block" in clash
                and all(vland(c) == norm(t[c]) for c in cols)
            ]
            for n in stuck:
                refuse(
                    f"{i}: --resolve vehicle cannot land the {n} block: its content is already the target's and only "
                    "the stamps differ, and the engine stamps a block only when its content changes; use "
                    f"--resolve {i}=target"
                )
            if stuck:
                continue
        if res == "target":
            continue
        loc = norm(t["current_location"])
        ucols = [c for c in UPDATE_COLS if c in dv and vland(c) != norm(t[c])]
        isteps = []
        if ucols:
            # round 6 (R5-1): --description re-renders body_md from the template, so it is passed only when
            # the vehicle changed the description; a field-only update keeps the target's body and edits
            # only its engine slots (the heading for --title)
            argv = ["update", "--id=" + i, "--db", "{DB}", "--location=" + loc]
            for c in ucols:
                argv.append("--{}={}".format(c.replace("_", "-"), vland(c)))
            isteps.append({"item": i, "from": i, "kind": "update", "argv": argv})
        for n, cols in BLOCKS:
            if n in v_blocks and f"the {n} block" not in same:
                k, argv = block_steps(i, loc, v, cols, rewr, foreign, label, n)
                isteps.append({"item": i, "from": i, "kind": k, "argv": argv})
        if life_v:
            for k, argv in lifecycle_steps(
                i,
                (norm(t["status"]), loc),
                v,
                vb_od if "obsolete_details" in dv else None,
                new_hist,
                rewr,
                foreign,
                label,
                refuse,
            ):
                isteps.append({"item": i, "from": i, "kind": k, "argv": argv})
        rerender = [
            s["kind"]
            for s in isteps
            if s["kind"] == "close"
            or (
                s["kind"] == "update"
                and any(x.startswith("--description=") for x in s["argv"])
            )
        ]
        if (
            rerender
            and res is None
            and unslotted(t["body_md"], i) != unslotted(b["body_md"], i)
        ):
            if merges and merges[-1].startswith(i + ":"):
                merges.pop()  # not a merge after all
            conflicts.append(
                "{}: the target changed the body outside the engine slots and the vehicle's {} re-renders "
                "it from the template, which would drop the target's text; --resolve {}=target or =vehicle "
                "decides".format(i, " and ".join(sorted(set(rerender))), i)
            )
            continue
        steps.extend(isteps)
        if norm(v["created_at"]) != norm(b["created_at"]):
            notes.append(
                "{}: created_at changed in the vehicle ({} -> {}); not carried (no engine command sets it; "
                "a close rewrites it, known engine defect)".format(
                    i, b["created_at"], v["created_at"]
                )
            )

    superseded, annotations, landing_checks, dup_rows, target_own, xref = (
        [],
        {},
        {},
        [],
        {},
        [],
    )
    if mode == "REPLAY":
        minted_new = {m[o]: o for o in own if o not in sup}
        # round 10 (R9-5): a reference is judged on the IDENTITY of the vehicle id it names, not on whether the
        # target lacks the number. A target item that names an own vehicle id X (one this landing moves to
        # another number) may mean the vehicle's X or, where the target holds X too, the target's own X; the
        # number alone cannot say which, so every such (item, id) pair must be declared: --annotate-foreign
        # TID=X (the vehicle's; a Foreign ids line is appended) or --target-own TID=X (the target's own item;
        # the text is left alone). Classes: XREF-SUPERSEDED (the item a --supersede lands on names the
        # superseded id), XREF-AMBIGUOUS (the target holds X as its own item), XREF-REBOUND (the target does
        # not hold X: an own id that lands elsewhere, or a number this landing mints for a vehicle item).
        ann = parse_decl("--annotate-foreign", a.annotate_foreign)
        town = parse_decl("--target-own", a.target_own)
        tok = id_patterns(prefix)[1]
        replayed_items = {s_["item"] for s_ in steps}
        flagged = {}
        for i in sorted(T):
            if len(T[i]) != 1:
                continue
            t = T[i][0]
            ft = item_foreign([t], prefix, a.foreign)
            # an id the vehicle's own text of the same item names as the item it lands as is the vehicle's
            # meaning, not a re-binding (a target that converged on the vehicle's post-map text)
            vnames = {
                x.group(0)
                for r_ in V.get(i, [])
                for c in TEXT_REWRITE
                for x in tok.finditer(norm(r_[c]))
            }
            for x in sorted(
                {x.group(0) for c in TEXT_REWRITE for x in tok.finditer(norm(t[c]))},
                key=num,
            ):
                if x == i or ft.has(num(x)):
                    continue
                if x in minted_new and minted_new[x] in vnames and sup.get(x) != i:
                    continue
                if sup.get(x) == i:
                    cls = "XREF-SUPERSEDED"
                elif x in own and m[x] != x:
                    cls = "XREF-AMBIGUOUS" if x in T else "XREF-REBOUND"
                elif x not in T and x in minted_new:
                    cls = "XREF-REBOUND"
                else:
                    continue
                flagged.setdefault(i, {})[x] = cls

        def what(i, x):
            if x in sup:
                return (
                    "the target's own item"
                    if x in T
                    else (
                        f"the vehicle's {minted_new[x]}"
                        if x in minted_new
                        else "no item"
                    )
                )
            if x in minted_new:
                return f"the vehicle's {minted_new[x]}"
            return "the target's own item" if x in T else "no item"

        for i in sorted(set(T) & (set(flagged) | set(ann) | set(town)), key=id_key):
            fl = flagged.get(i, {})
            a_ids, o_ids = ann.get(i, set()), town.get(i, set())
            if i in ann and i in town and ann[i] is None and town[i] is None:
                refuse(
                    f"--annotate-foreign {i} and --target-own {i} both without ids: name which id is which"
                )
                continue
            if i in ann and ann[i] is None:
                a_ids = set(fl) - (o_ids or set())
            if i in town and town[i] is None:
                o_ids = {x for x, c in fl.items() if c == "XREF-AMBIGUOUS"} - a_ids
            if not fl:
                for opt in [
                    o_
                    for o_, d_ in (("--annotate-foreign", ann), ("--target-own", town))
                    if i in d_
                ]:
                    refuse(f"{opt} {i}: the item names no provisional vehicle id")
                continue
            for opt, ids in (("--annotate-foreign", a_ids), ("--target-own", o_ids)):
                for x in sorted(ids - set(fl), key=num):
                    refuse(
                        f"{opt} {i}={x}: the item does not name {x} as a vehicle id that lands elsewhere"
                    )
            for x in sorted(a_ids & o_ids, key=num):
                refuse(
                    f"{i}: {x} is declared both the vehicle's (--annotate-foreign) and the target's (--target-own)"
                )
            for x in sorted(o_ids & set(fl), key=num):
                if fl[x] != "XREF-AMBIGUOUS":
                    refuse(
                        f"--target-own {i}={x}: the target holds no item {x} of its own that the text could mean ({fl[x]})"
                    )
            a_ok = sorted(a_ids & set(fl), key=num)
            for x in sorted(set(fl) - a_ids - o_ids, key=num):
                c = fl[x]
                if c == "XREF-SUPERSEDED":
                    refuse(
                        f"XREF-SUPERSEDED {i}: names {x}, the vehicle id this landing supersedes onto {i}; after the "
                        f"landing {x} is {what(i, x)}; --annotate-foreign {i} declares it a foreign id"
                    )
                elif c == "XREF-AMBIGUOUS":
                    refuse(
                        f"XREF-AMBIGUOUS {i}: names {x}, which the target holds as its own item and the vehicle holds "
                        f"as another item that lands as {m[x]}; --annotate-foreign {i}={x} declares it the vehicle's, "
                        f"--target-own {i}={x} the target's"
                    )
                elif x in minted_new:
                    refuse(
                        f"XREF-REBOUND {i}: names {x}, which the target does not hold and this landing mints for the "
                        f"vehicle's {minted_new[x]}; --annotate-foreign {i} declares it a foreign id"
                    )
                else:
                    refuse(
                        f"XREF-REBOUND {i}: names {x}, which the target does not hold; the vehicle's {x} lands as {m[x]}; "
                        f"--annotate-foreign {i} declares it a foreign id"
                    )
            for x in sorted(fl, key=num):
                xref.append(
                    [
                        i,
                        x,
                        fl[x],
                        "annotate"
                        if x in a_ok
                        else "target-own"
                        if x in o_ids
                        else "undeclared",
                    ]
                )
            if sorted(o_ids & set(fl), key=num):
                target_own[i] = sorted(o_ids & set(fl), key=num)
            if not a_ok:
                continue
            if i in replayed_items:
                refuse(
                    f"--annotate-foreign {i}: the landing also replays a vehicle change of the item; annotate it by "
                    "hand after the landing"
                )
                continue
            line = ANNOTATE_LINE + ", ".join(a_ok)
            annotations[i] = line
            steps.append(
                {
                    "item": i,
                    "from": i,
                    "kind": "annotate",
                    "argv": [
                        "update",
                        "--id=" + i,
                        "--db",
                        "{DB}",
                        "--location=" + norm(T[i][0]["current_location"]),
                        "--description=" + norm(T[i][0]["description"]) + "\n\n" + line,
                    ],
                }
            )
        for opt, d_ in (("--annotate-foreign", ann), ("--target-own", town)):
            for i in sorted(set(d_) - set(T), key=id_key):
                refuse(f"{opt} {i}: the target holds no such item")
        # round 9 (F3) and round 10 (R9-6): landing-time duplicate checks against target items the vehicle
        # never saw; the rules are dup_rule_errors, which verify applies to the plan's rows again
        rows_in = [
            (f"--dup-resolution line {n}: ", vid, tid, verdict, reason)
            for n, vid, tid, verdict, reason in (
                read_dup_resolution(a.dup_resolution) if a.dup_resolution else []
            )
        ]

        def dl_count(vid):
            return (
                len(DUP_LINE.findall(norm(V[vid][0]["description"])))
                if len(V.get(vid, [])) == 1
                else 0
            )

        def t_text(tid):
            return (
                "\n".join(norm(T[tid][0][c]) for c in TEXT_REWRITE)
                if len(T.get(tid, [])) == 1
                else ""
            )

        errs = dup_rule_errors(
            rows_in, set(T), set(minted_new.values()), sup, dl_count, t_text
        )
        for e in errs:
            refuse(e)
        if not errs:
            dup_rows = [
                [vid, tid, verdict, reason] for _, vid, tid, verdict, reason in rows_in
            ]
        decided = {(r_[0], r_[1]) for r_ in dup_rows} | set(sup.items())
        for vid, tid, name in shared_path_pairs(V, T, own, m, sup, prefix):
            if (vid, tid) not in decided:
                refuse(
                    f"SHARED-PATH {vid}: names {name}, which the target's open {tid} names too, and no --dup-resolution row "
                    "gives the pair a verdict (section 11.4.214)"
                )
        # the --supersede backing (round 10, R9-7) is one of the dup_rule_errors rules since round 11
        target_sha = sha256_file(paths["target"])
        for vid in sorted(
            {r_[0] for r_ in dup_rows if r_[2] != "SAME-DEFECT"}, key=num
        ):
            rows_ = sorted(
                ((t_, v_, r_) for o_, t_, v_, r_ in dup_rows if o_ == vid),
                key=lambda x: num(x[0]),
            )
            landing_checks[m[vid]] = landing_check(rows_, target_sha)
        for old in own:
            v = one_row(V, old)
            if v is None:
                continue
            if old in sup:
                superseded.append(
                    {
                        "vehicle_id": old,
                        "target_id": sup[old],
                        "title": norm(v["title"]),
                        "type": norm(v["type"]),
                        "status": norm(v["status"]),
                        "description": norm(v["description"]),
                        "description_sha256": hashlib.sha256(
                            norm(v["description"]).encode()
                        ).hexdigest(),
                    }
                )
                continue
            new = m[old]
            label = f"own {old}"
            foreign = item_foreign([v], prefix, a.foreign)
            rw = {}
            for col in TEXT_REWRITE:
                rw[col], _ = rewr.text(norm(v[col]), foreign, f"{label} {col}")
            if new in landing_checks:
                lines_ = rw["description"].split("\n")
                k_ = next(k for k, ln in enumerate(lines_) if DUP_LINE.match(ln))
                lines_[k_] = lines_[k_].rstrip() + " " + landing_checks[new]
                rw["description"] = "\n".join(lines_)
            kv = {
                c: rewr.keep(norm(v[c]), foreign, f"{label} {c}")
                for c in ("type", "severity", "created_by", "assigned_to")
            }
            argv = [
                "add",
                kv["type"],
                kv["severity"],
                "--db",
                "{DB}",
                "--id=" + new,
                "--title=" + rw["title"],
                "--description=" + rw["description"],
            ]
            if kv["created_by"]:
                argv.append("--created-by=" + kv["created_by"])
            if kv["assigned_to"]:
                argv.append("--assigned-to=" + kv["assigned_to"])
            steps.append({"item": new, "from": old, "kind": "add", "argv": argv})
            for n, cols in BLOCKS:
                if norm(v[cols[0]]) not in ("", "UNSET"):
                    k, argv = block_steps(
                        new, "Issues", v, cols, rewr, foreign, label, n
                    )
                    steps.append({"item": new, "from": old, "kind": k, "argv": argv})
            for c in REFUSED_COLS:
                if norm(v[c]) and c != "representation":
                    refuse(f"{old}: {c} is set ({v[c]!r}), which add cannot carry")
            if norm(v["representation"]) not in ("", "section"):
                refuse(
                    "{}: representation {!r} cannot be replayed".format(
                        old, v["representation"]
                    )
                )
            new_hist = [
                h for hid, h in sorted(hist["vehicle"].items()) if h["atm_id"] == old
            ]
            for k, argv in lifecycle_steps(
                new,
                ("Queued", "Issues"),
                v,
                obs["vehicle"].get(old),
                new_hist,
                rewr,
                foreign,
                label,
                refuse,
            ):
                steps.append({"item": new, "from": old, "kind": k, "argv": argv})
    if a.repo_root and mode == "REPLAY":
        for i in sorted(V):
            for row in V[i]:
                foreign = item_foreign([row], prefix, a.foreign)
                for col in ("reproduction_red_cmd", "reproduction_green_cmd"):
                    for hit in scripts_naming_moved(
                        row[col], a.repo_root, m, prefix, foreign
                    ):
                        refuse(
                            f"{i} {col} runs {hit}: after the re-mint the script would test another item"
                        )
    plan = {
        "schema": PLAN_SCHEMA,
        "prefix": prefix,
        "mode": mode,
        "sha256": {k: sha256_file(p) for k, p in paths.items()},
        "map": [[o, m[o]] for o in sorted(m, key=num)],
        "resolutions": resolutions,
        "foreign_extra": list(a.foreign),
        "base_changes": base_changes,
        "merges": merges,
        "conflicts": conflicts,
        "refusals": refusals,
        "notes": notes,
        "steps": steps if mode == "REPLAY" else [],
        "supersede": [
            [v_, t_] for v_, t_ in sorted(sup.items(), key=lambda x: num(x[0]))
        ],
        "superseded": superseded,
        "annotations": annotations,
        "dup_resolutions": dup_rows,
        "landing_checks": landing_checks,
        "target_own": target_own,
        "xref": xref,
    }
    return plan


def cmd_plan(a):
    try:
        plan = make_plan(a)
    except Refusal as e:
        # round 6 (R5-2): a refusal raised while the plan is made (the rewriter's, mostly) still writes a plan,
        # as the usage text says, so it can be read; it holds that one refusal and no step, and replay and
        # verify refuse it
        paths = {"vehicle": a.vehicle_db, "base": a.base_db, "target": a.target_db}
        plan = {
            "schema": PLAN_SCHEMA,
            "prefix": a.prefix,
            "mode": "REFUSED",
            "sha256": {k: sha256_file(p) for k, p in paths.items()},
            "map": [],
            "resolutions": {},
            "foreign_extra": list(a.foreign),
            "base_changes": [],
            "merges": [],
            "conflicts": [],
            "refusals": [str(e)],
            "notes": ["the plan stopped at this refusal; later items were not read"],
            "steps": [],
            "supersede": [],
            "superseded": [],
            "annotations": {},
            "dup_resolutions": [],
            "landing_checks": {},
            "target_own": {},
            "xref": [],
        }
    with open(a.out, "w", encoding="utf-8") as h:
        json.dump(plan, h, ensure_ascii=False, indent=1, sort_keys=True)
        h.write("\n")
    if a.map_out:
        with open(a.map_out, "w", encoding="utf-8") as h:
            h.write("old\tnew\n" + "".join(f"{o}\t{n}\n" for o, n in plan["map"]))
    for c in plan["base_changes"]:
        print(
            "BASE-CHANGE {} vehicle={} target={}{}".format(
                c["id"],
                ",".join(c["vehicle_changed"]),
                ",".join(c["target_changed"]) or "-",
                " resolved=" + c["resolution"] if c["resolution"] else "",
            )
        )
    for v_, t_ in plan["supersede"]:
        print(f"SUPERSEDE {v_} -> {t_} (lands on the target's item; no row minted)")
    for i_, x_, c_, d_ in plan["xref"]:
        print(f"XREF {i_} names {x_}: {c_}, {d_}")
    for t_, line in sorted(plan["annotations"].items()):
        print(f"ANNOTATE {t_}: {line}")
    for t_, ids_ in sorted(plan["target_own"].items()):
        print(
            "TARGET-OWN {}: {} mean the target's own items".format(t_, ", ".join(ids_))
        )
    for n_, lc in sorted(plan["landing_checks"].items()):
        print(f"LANDING-CHECK {n_}: {lc}")
    for x in plan["merges"]:
        print("MERGE " + x)
    for x in plan["notes"]:
        print("NOTE " + x)
    for x in plan["conflicts"]:
        print("CONFLICT " + x)
    for x in plan["refusals"]:
        print("REFUSED " + x)
    mm = plan["map"]
    print(
        f"RESULT: {'PLAN' if not plan['conflicts'] and not plan['refusals'] else 'NOT-LANDABLE'} mode={plan['mode']} own={len(mm)} base_changes={len(plan['base_changes'])} steps={len(plan['steps'])} conflicts={len(plan['conflicts'])} refusals={len(plan['refusals'])} first={mm[0][1] if mm else '-'} last={mm[-1][1] if mm else '-'}"
    )
    return 0 if not plan["conflicts"] and not plan["refusals"] else 1


def load_plan(path):
    try:
        with open(path, encoding="utf-8") as h:
            plan = json.load(h)
    except (OSError, ValueError) as e:
        raise Blind(f"plan unreadable: {e}")
    if not isinstance(plan, dict) or plan.get("schema") != PLAN_SCHEMA:
        raise Blind(f"plan has no {PLAN_SCHEMA} schema: {path}")
    for k in (
        "sha256",
        "map",
        "steps",
        "conflicts",
        "refusals",
        "resolutions",
        "mode",
        "prefix",
        "supersede",
        "superseded",
        "annotations",
        "dup_resolutions",
        "landing_checks",
        "target_own",
        "xref",
    ):
        if k not in plan:
            raise Blind(f"plan lacks {k!r}")
    return plan


def cmd_replay(a):
    plan = load_plan(a.plan)
    if plan["conflicts"] or plan["refusals"]:
        raise Refusal(
            f"the plan has {len(plan['conflicts'])} conflict(s) and {len(plan['refusals'])} refusal(s); it cannot be replayed"
        )
    if plan["mode"] != "REPLAY":
        raise Refusal(
            "the plan is {}: copy the vehicle database, there is nothing to replay".format(
                plan["mode"]
            )
        )
    steps = plan["steps"]
    if not a.apply:
        for p in steps:
            print(json.dumps(p["argv"], ensure_ascii=False))
        print(f"RESULT: DRY-RUN steps={len(steps)}")
        return 0
    if not a.engine or not a.db:
        print("remint_ids: --apply needs --engine and --db", file=sys.stderr)
        return 2
    if not os.path.isfile(a.db):
        raise Blind(f"target copy not found: {a.db}")
    wal = a.db + "-wal"
    if os.path.isfile(wal) and os.path.getsize(wal) > 0:
        raise Refusal(
            f"{a.db} has a non-empty -wal sidecar; checkpoint it before the replay (the sha256 check reads the main file)"
        )
    got = sha256_file(a.db)
    if got != plan["sha256"]["target"]:
        raise Refusal(
            "the target copy's sha256 {} is not the plan's target {}: re-plan against this target".format(
                got[:12], plan["sha256"]["target"][:12]
            )
        )
    for k, p in enumerate(steps, 1):
        argv = [a.engine] + [x.replace("{DB}", a.db) for x in p["argv"]]
        # check=False deliberately: a failing step is a reported STOPPED outcome whose captured output is
        # written below; raising here would replace that diagnostic with a traceback
        r = subprocess.run(argv, capture_output=True, text=True, check=False)
        print(f"step {k} {p['kind']} {p['item']} rc={r.returncode}")
        if r.returncode != 0:
            sys.stderr.write(r.stdout[-600:] + r.stderr[-600:])
            print(
                f"RESULT: STOPPED at step {k} of {len(steps)} (the target copy is partly replayed: discard it)"
            )
            return 1
    print(f"RESULT: APPLIED steps={len(steps)} items={len(plan['map'])}")
    return 0


# ---------------------------------------------------------------- verify: an independent oracle


def v_foreign_numbers(texts, prefix, extra_specs):
    """Separate reading of the Foreign ids declarations: (set of numbers, list of (lo, hi))."""
    nums, spans = set(), []
    idp = re.compile(re.escape(prefix) + r"-([0-9]+)")
    for text in texts:
        for line in (text or "").split("\n"):
            if not line.startswith("Foreign ids"):
                continue
            body = line.split(":", 1)[1] if ":" in line else ""
            pos = 0
            while True:
                mm = idp.search(body, pos)
                if not mm:
                    break
                lo = int(mm.group(1))
                rest = body[mm.end() :]
                sep = re.match(r"(\.\.|–)(" + re.escape(prefix) + r"-)?([0-9]+)", rest)
                if sep:
                    hi = int(sep.group(3))
                    spans.append((min(lo, hi), max(lo, hi)))
                    pos = mm.end() + sep.end()
                else:
                    nums.add(lo)
                    pos = mm.end()
    for spec in extra_specs:
        for part in spec.split(","):
            part = part.strip()
            if part:
                ends = [int(x) for x in re.findall(r"[0-9]+", part)]
                spans.append((min(ends), max(ends)))
    return nums, spans


def v_is_foreign(n, fset):
    nums, spans = fset
    return n in nums or any(lo <= n <= hi for lo, hi in spans)


def v_split(text, prefix):
    """Split text into (skeleton pieces, id tokens). A token is a single id or a range."""
    p = re.escape(prefix)
    pat = re.compile(
        r"(?<![\w-])(" + p + r"-[0-9]+(?:(?:\.\.|–)(?:" + p + r"-)?[0-9]+)?)(?![-\w])"
    )
    pieces = pat.split(text or "")
    return pieces[0::2], pieces[1::2]


def v_expect(token, m, fset, prefix):
    ends = re.findall(r"[0-9]+", token)
    if len(ends) == 1:
        n = int(ends[0])
        if v_is_foreign(n, fset) or token not in m:
            return token
        return m[token]
    lo, hi = int(ends[0]), int(ends[1])
    sep = ".." if ".." in token else "–"
    own_in = [k for k in m if lo <= num(k) <= hi and not v_is_foreign(num(k), fset)]
    if not own_in:
        return token
    first, last = (
        token.split(sep)[0],
        "{}-{}".format(prefix, token.split(sep)[1].rsplit("-", 1)[-1]),
    )
    return f"{m.get(first, first)}{sep}{m.get(last, last)}"


V_DASH = "\u2010-\u2015\u2212\u2e3a\u2e3b\ufe58\ufe63\uff0d~\u301c"


def v_text_rules(text, m, fset, prefix):
    """verify's own reading of the rules a landed text obeys, written apart from the Rewriter (R4-4, R4-5):
    a moved id in non-ASCII digits, and any pair of ids written as a range (any connector) that holds a
    moved id, cannot land. A planner that let one through is caught here."""
    p = re.escape(prefix)
    moved = {num(k): k for k in m}
    for u in re.finditer(r"(?<![\w-])" + p + r"-(\d+)", text):
        if (
            not u.group(1).isascii()
            and int(u.group(1)) in moved
            and not v_is_foreign(int(u.group(1)), fset)
        ):
            return f"id {u.group(0)} is written with non-ASCII digits"
    pat = re.compile(
        r"(?<![\w-])((?i:between)\s+)?"
        + p
        + r"-([0-9]+)(\s*(?:\.\.\.?|…|["
        + V_DASH
        + r"])\s*"
        r"|\s+--?\s+|-(?="
        + p
        + r"-)|\s+(?i:to|through|thru|till|until|and)\s+)("
        + p
        + r"-)?([0-9]+)(?![\w-])"
    )
    pos = 0
    while True:
        r = pat.search(text, pos)
        if not r:
            return None
        pos = r.end(3)
        conn = r.group(3).strip().lower()
        if conn == "and" and not r.group(1):
            continue  # a list, not a range
        lo, hi = int(r.group(2)), int(r.group(5))
        a, b = min(lo, hi), max(lo, hi)
        inside = [n for n in sorted(moved) if a <= n <= b and not v_is_foreign(n, fset)]
        if not inside:
            continue
        nums, spans = fset
        new = sorted(num(m[moved[n]]) for n in inside)
        if r.group(3) == "-":
            return f"range {r.group(0)!r} joins ids with a hyphen"
        if r.group(4) is None:
            return f"range {r.group(0)!r} is a short form"
        if lo > hi:
            return f"range {r.group(0)!r} is reverse"
        if any(a <= n <= b for n in nums) or any(
            not (h < a or item > b) for item, h in spans
        ):
            return f"range {r.group(0)!r} mixes foreign and moved ids"
        if len(inside) != b - a + 1:
            return f"range {r.group(0)!r} is partly moved"
        if new != list(range(new[0], new[0] + len(new))):
            return f"range {r.group(0)!r} maps to ids that are not contiguous"


def v_compare(want_text, got_text, m, fset, prefix):
    """None when got_text is want_text with exactly the expected id rewrites; else a reason."""
    rule = v_text_rules(want_text or "", m, fset, prefix)
    if rule:
        return rule
    sk_w, tk_w = v_split(want_text, prefix)
    sk_g, tk_g = v_split(got_text, prefix)
    if sk_w != sk_g:
        # strict=False ON PURPOSE: this loop only NAMES the first differing piece, and the two
        # piece lists are allowed to differ in LENGTH -- that is a legitimate finding, reported by
        # the `piece count` message right below when no differing position exists inside the common
        # prefix. `strict=True` would raise ValueError instead of returning that reason, and the
        # truncation here cannot hide a real difference: any length mismatch either shows up as a
        # differing pair inside the overlap or falls through to the explicit piece-count message.
        for k, (x, y) in enumerate(zip(sk_w, sk_g, strict=False)):
            if x != y:
                return f"text differs outside the ids near {x[:40]!r}"
        return f"text differs outside the ids (piece count {len(sk_w)} vs {len(sk_g)})"
    if len(tk_w) != len(tk_g):
        return "id count differs"
    # strict=True: the `id count differs` guard immediately above already refused unequal counts,
    # and ids are compared position by position; a truncated `zip` would check only a prefix and
    # certify a rewrite whose tail ids landed wrongly.
    for x, y in zip(tk_w, tk_g, strict=True):
        e = v_expect(x, m, fset, prefix)
        if y != e:
            return f"id {x} landed as {y}, expected {e}"
    return None


def verify_needles():
    m = {"P-5": "P-21", "P-6": "P-22", "P-7": "P-23"}
    f = v_foreign_numbers(["Foreign ids (other tracker): P-6"], "P", [])
    cases = [
        ("P-5 and P-6", "P-21 and P-6", f, True),  # P-6 foreign stays
        (
            "P-5 and P-6",
            "P-21 and P-22",
            f,
            False,
        ),  # foreign re-pointed: must be caught (R3-2 needle)
        ("see P-5..P-7", "see P-21..P-23", ({0}, []), True),
        ("see P-5..P-7", "see P-21..P-7", ({0}, []), False),
        ("P-5 x", "P-21 y", ({0}, []), False),  # skeleton change
        ("no ids", "no ids", ({0}, []), True),
        (
            "see P-4 to P-6",
            "see P-4 to P-22",
            ({0}, []),
            False,
        ),  # loose partly moved range (R4-4)
        ("see P-4..P-6", "see P-4..P-22", ({0}, []), False),  # tight partly moved range
        (
            "see P-5 to P-7",
            "see P-21 to P-23",
            ({0}, []),
            True,
        ),  # a loose range, every id moved
        ("see P-4 and P-6", "see P-4 and P-22", ({0}, []), True),  # a list, not a range
        (
            "see P-\uff15",
            "see P-\uff15",
            ({0}, []),
            False,
        ),  # a moved id in fullwidth digits (R4-5)
        (
            "see P-5-P-6",
            "see P-5-P-6",
            ({0}, []),
            False,
        ),  # moved ids joined by a hyphen (round 5)
        (
            "see between P-4 and P-6",
            "see between P-4 and P-22",
            ({0}, []),
            False,
        ),  # `between ... and` is a range
        (
            "see P-5 to 7",
            "see P-21 to 7",
            ({0}, []),
            False,
        ),  # a short-form range of moved ids
        (
            "see P-7 to P-5",
            "see P-23 to P-21",
            ({0}, []),
            False,
        ),  # a reverse range of moved ids
    ]
    m2 = {"P-5": "P-21", "P-6": "P-30"}
    cases2 = [
        ("see P-5 to P-6", "see P-21 to P-30", ({0}, []), False)
    ]  # moved ids that land apart
    for mm, cs in ((m, cases), (m2, cases2)):
        for want, got, fset, ok in cs:
            if (v_compare(want, got, mm, fset, "P") is None) != ok:
                return "needle {!r} -> {!r} expected {}".format(
                    want, got, "match" if ok else "mismatch"
                )
    return None


# verify's partition of the item columns into landing units; a column outside it would go uncompared
V_UNITS = (
    ["atm_id"]
    + UPDATE_COLS
    + REFUSED_COLS
    + LIFECYCLE
    + [c for _, cols in BLOCKS for c in cols]
    + [c for n, _ in BLOCKS for c in STAMPS[n]]
    + ["body_md", "created_at", "last_modified"]
)


def cmd_verify(a):
    needle = verify_needles()
    if needle:
        raise Blind(f"verify control needle failed: {needle}")
    if sorted(V_UNITS) != sorted(ITEM_COLUMNS) or len(set(V_UNITS)) != len(V_UNITS):
        raise Blind(
            f"verify's landing units do not partition the item columns: {sorted(set(V_UNITS) ^ set(ITEM_COLUMNS))}"
        )
    plan = load_plan(a.plan)
    if plan["conflicts"] or plan["refusals"]:
        raise Refusal(
            f"the plan has {len(plan['conflicts'])} conflict(s) and {len(plan['refusals'])} refusal(s): it was never landable, so there is no landing to verify"
        )
    for k, p in (
        ("vehicle", a.vehicle_db),
        ("base", a.base_db),
        ("target", a.target_db),
    ):
        if not os.path.isfile(p) or sha256_file(p) != plan["sha256"][k]:
            raise Refusal(f"the {k} database is not the one the plan was made from")
    m = {}
    for pair in plan["map"]:
        if not (isinstance(pair, list) and len(pair) == 2):
            raise Blind(f"plan map entry does not parse: {pair!r}")
        m[pair[0]] = pair[1]
    prefix = plan["prefix"]
    if m:
        m, mp = check_map(m)
        if mp != prefix:
            raise Blind(f"plan map prefix {mp} is not the plan prefix {prefix}")
    res = plan["resolutions"]
    cv, cb, ct, cr = ro(a.vehicle_db), ro(a.base_db), ro(a.target_db), ro(a.db)
    V, B, T, R = rows_by_id(cv), rows_by_id(cb), rows_by_id(ct), rows_by_id(cr)
    HV, HT, HR, HB = history(cv), history(ct), history(cr), history(cb)
    OV, OB, OT, OR = obsolete(cv), obsolete(cb), obsolete(ct), obsolete(cr)
    bad, known = [], []
    idrx = re.compile(re.escape(prefix) + r"-[0-9]+")
    own = sorted((i for i in set(V) - set(B) if idrx.fullmatch(i)), key=num)
    for i in sorted(set(V) - set(B)):
        if not idrx.fullmatch(i):
            bad.append(
                f"{i}: a new vehicle id that is not {prefix}-<ASCII digits>; the planner refuses it"
            )
    if sorted(m) != own:
        bad.append(
            f"the plan's map keys are not the own set the vehicle and base give ({len(m)} vs {len(own)})"
        )
    if plan["mode"] == "FAST-FORWARD":
        if set(R) != set(V):
            bad.append("FAST-FORWARD: the landed ids are not the vehicle ids")
        for i in sorted(set(R) & set(V)):
            if R[i] != V[i]:
                bad.append(f"FAST-FORWARD: {i} differs from the vehicle")
        for t in OTHER_TABLES + ["obsolete_details", "item_history"]:
            if table_rows(cr, t) != table_rows(cv, t):
                bad.append(f"FAST-FORWARD: table {t} differs from the vehicle")
        return report(bad, known, len(V), "FAST-FORWARD")
    sup = {}
    for pair in plan["supersede"]:
        if not (isinstance(pair, list) and len(pair) == 2) or m.get(pair[0]) != pair[1]:
            raise Blind(f"plan supersede entry is not a map pair: {pair!r}")
        sup[pair[0]] = pair[1]
    for vid, tid in sup.items():
        if tid not in T or tid in B:
            bad.append(
                f"{vid} -> {tid}: a superseded id must land on an item the target added"
            )
    minted = {o: n for o, n in m.items() if o not in sup}
    want_ids = set(T) | set(minted.values())
    if set(R) != want_ids:
        bad.append(
            f"landed ids: missing {sorted(want_ids - set(R))[:5]}, extra {sorted(set(R) - want_ids)[:5]}"
        )
    inv = {new: old for old, new in m.items()}

    def fset_for(rows):
        return v_foreign_numbers(
            [norm(r.get(c)) for r in rows for c in TEXT_REWRITE + ["body_md"]],
            prefix,
            plan.get("foreign_extra") or [],
        )

    def same_text(i, col, want, got, fset):
        why = v_compare(norm(want), norm(got), m, fset, prefix)
        if why:
            bad.append(f"{i} {col}: {why}")
            return
        # referent identity: every rewritten id must name the same item it named in the vehicle
        _, tw = v_split(norm(want), prefix)
        _, tg = v_split(norm(got), prefix)
        # strict=True: the two id lists are the SAME `v_split` results `v_compare` just compared, and
        # it returns the reason "id count differs" (so `why` above would be truthy and we would have
        # returned) whenever those counts disagree. Equal by contract, not by luck: a truncated `zip`
        # here would check only a prefix of the referents and could accept a rewrite whose tail ids
        # name a DIFFERENT item.
        for x, y in zip(tw, tg, strict=True):
            if x != y and "." not in x and "–" not in x and sup.get(x) != y:
                vr, rr = V.get(x), R.get(y)
                if (
                    not vr
                    or not rr
                    or v_split(norm(vr[0]["title"]), prefix)[0]
                    != v_split(norm(rr[0]["title"]), prefix)[0]
                    or vr[0]["type"] != rr[0]["type"]
                    or norm(vr[0]["created_by"]) != norm(rr[0]["created_by"])
                ):
                    bad.append(
                        f"{i} {col}: {x} now names {y}, which is not the item {x} named in the vehicle"
                    )

    def compare_row(i, want, got, fset, cols_text, cols_exact):
        for c in cols_text:
            same_text(i, c, want[c], got[c], fset)
        for c in cols_exact:
            if norm(want[c]) != norm(got[c]):
                bad.append(f"{i} {c}: landed {got[c]!r}, expected {want[c]!r}")

    exact_all = [
        c
        for c in ITEM_COLUMNS
        if c not in TEXT_REWRITE + ["body_md", "atm_id", "created_at", "last_modified"]
    ]
    replayed = set()
    for i in sorted(set(B) & set(V)):
        vb_same = V[i] == B[i] and OV.get(i) == OB.get(i)
        if vb_same:
            continue
        if len(V[i]) != 1 or len(B[i]) != 1:
            bad.append(f"{i}: not one row in vehicle or base")
            continue
        v, b = V[i][0], B[i][0]
        dv = [
            c
            for c in UPDATE_COLS + REPRO + INV + LIFECYCLE + REFUSED_COLS
            if norm(v[c]) != norm(b[c])
        ]
        od_changed = OV.get(i) != OB.get(i)
        if not dv and not od_changed:
            continue
        if res.get(i) == "target" or i not in T:
            continue
        replayed.add(i)
        if i not in R or len(R[i]) != 1:
            bad.append(f"{i}: not one landed row")
            continue
        t, r = T[i][0], R[i][0]
        fset = fset_for([v, b])
        rv = res.get(i) == "vehicle"
        t_od = OT.get(i) != OB.get(i)
        tch = {
            c
            for c in V_UNITS
            if c not in ("atm_id", "body_md", "created_at", "last_modified")
            and norm(t[c]) != norm(b[c])
        }

        def same_change(c, v=v, t=t, fset=fset):  # bound at definition (B023)
            if c in TEXT_REWRITE:
                return v_compare(norm(v[c]), norm(t[c]), m, fset, prefix) is None
            return norm(v[c]) == norm(t[c])

        def land(
            c, side, why_target, i=i, v=v, t=t, r=r, fset=fset
        ):  # bound at definition (B023)
            if side == "vehicle":
                if c in TEXT_REWRITE:
                    same_text(i, c, v[c], r[c], fset)
                elif norm(v[c]) != norm(r[c]):
                    bad.append(f"{i} {c}: landed {r[c]!r}, vehicle {v[c]!r}")
            elif norm(t[c]) != norm(r[c]):
                bad.append(f"{i} {c}: landed {r[c]!r}, target {t[c]!r} ({why_target})")

        # each unit lands from one side: the vehicle when only it changed the unit (or --resolve vehicle
        # decided a conflict), the target otherwise; an unresolved conflict is a mismatch (R4-1, R4-2)
        for c in UPDATE_COLS + REFUSED_COLS:
            if c not in dv:
                land(c, "target", "a column the vehicle did not change")
            elif c in tch and same_change(c):
                land(c, "target", "both sides made the same change")
            elif c in tch and not rv:
                bad.append(
                    f"{i}: both changed {c}, and the plan has no --resolve for it"
                )
            else:
                land(c, "vehicle", "")
        for n, cols in BLOCKS:
            unit = cols + STAMPS[n]
            v_ch, t_ch = any(c in dv for c in cols), any(c in tch for c in unit)
            if not v_ch:
                for c in unit:
                    land(c, "target", "a block the vehicle did not change")
            elif (
                t_ch
                and all(same_change(c) for c in cols)
                and all(norm(v[c]) == norm(t[c]) for c in STAMPS[n])
            ):
                for c in unit:
                    land(c, "target", "both sides made the same change")
            elif t_ch and not rv:
                bad.append(
                    f"{i}: both changed the {n} block, and the plan has no --resolve for it"
                )
            else:
                for c in unit:
                    land(c, "vehicle", "")
        life_v = any(c in dv for c in LIFECYCLE) or od_changed
        life_t = any(c in tch for c in LIFECYCLE) or t_od
        if not rv and ((life_v and (tch or t_od)) or (life_t and (dv or od_changed))):
            bad.append(
                f"{i}: a lifecycle change on one side and a change on the other, and the plan has no --resolve for it"
            )
        for c in LIFECYCLE:
            land(
                c,
                "vehicle" if life_v else "target",
                "a lifecycle the vehicle did not change",
            )
        if not od_changed and OR.get(i) != OT.get(i):
            bad.append(
                f"{i} obsolete_details: differs from the target, and the vehicle did not change it"
            )
        tdiff = sorted(tch) + (["obsolete_details"] if t_od else [])
        check_body(i, v, b, t, r, tdiff, rv, fset, plan["steps"], same_text, bad)
        if od_changed:
            check_od(i, OV.get(i), OR.get(i), m, fset, prefix, bad)
        if norm(r["created_at"]) != norm(t["created_at"]):
            closed = [
                h
                for h in HR.values()
                if h["atm_id"] == i
                and h["id"] not in HT
                and h["event_type"] in CLOSURE_EVENTS
            ]
            (known if closed else bad).append(
                "{} created_at: landed {}, target {}{}".format(
                    i,
                    r["created_at"],
                    t["created_at"],
                    " (KNOWN engine defect: close rewrites it)" if closed else "",
                )
            )
        check_history(i, i, HV, HB, HT, HR, bad, known, own_item=False)

    # round 9 (F2), round 10 (R9-5): every id a target item names that is an own vehicle id moved to another
    # number, a number minted for a vehicle item, or the superseded id of the item's own --supersede must be
    # in exactly one of the plan's annotation (the vehicle's id) or target_own (the target's own item, only
    # where the target holds the number). Recomputed here from the databases, never read from the plan.
    vtok = re.compile(r"(?<![\w-])" + re.escape(prefix) + r"-[0-9]+\b(?!-)")
    want_annot, ann_bad = {}, []
    minted_vals = set(minted.values())
    for i in sorted(set(T)):
        if len(T[i]) != 1:
            continue
        t_names = {
            x.group(0) for c in TEXT_REWRITE for x in vtok.finditer(norm(T[i][0][c]))
        }
        nums_t, spans_t = v_foreign_numbers(
            [norm(T[i][0][c]) for c in TEXT_REWRITE],
            prefix,
            plan.get("foreign_extra") or [],
        )
        v_names = {
            x.group(0)
            for r_ in V.get(i, [])
            for c in TEXT_REWRITE
            for x in vtok.finditer(norm(r_[c]))
        }
        meant = {x for x in t_names if inv.get(x) in v_names}

        def t_foreign(x, nums_t=nums_t, spans_t=spans_t):  # bound at definition (B023)
            return num(x) in nums_t or any(lo <= num(x) <= hi for lo, hi in spans_t)

        need = {
            x
            for x in t_names
            if x != i
            and not t_foreign(x)
            and (
                sup.get(x) == i
                or (
                    x not in meant
                    and (
                        (x in own and m.get(x) != x)
                        or (x not in T and x in minted_vals)
                    )
                )
            )
        }
        p_ann = plan["annotations"].get(i)
        a_ids = set()
        if p_ann is not None:
            if isinstance(p_ann, str) and p_ann.startswith(V_ANNOTATE):
                a_ids = set(p_ann[len(V_ANNOTATE) :].split(", "))
            else:
                ann_bad.append(i)
        o_ids = set(plan["target_own"].get(i) or [])
        if (need or a_ids or o_ids) and (
            a_ids & o_ids
            or (a_ids | o_ids) != need
            or any(x not in T or sup.get(x) == i for x in o_ids)
            or (a_ids and p_ann != V_ANNOTATE + ", ".join(sorted(a_ids, key=num)))
        ):
            ann_bad.append(i)
        if a_ids:
            want_annot[i] = p_ann
        if i not in R or len(R[i]) != 1:
            continue
        r_texts = [norm(R[i][0][c]) for c in TEXT_REWRITE]
        r_names = {x.group(0) for t_ in r_texts for x in vtok.finditer(t_)}
        nums_r, spans_r = v_foreign_numbers(
            r_texts, prefix, plan.get("foreign_extra") or []
        )
        for x in sorted((t_names & r_names) - meant, key=num):
            if (
                x not in T
                and x in R
                and not (
                    num(x) in nums_r or any(lo <= num(x) <= hi for lo, hi in spans_r)
                )
            ):
                bad.append(
                    f"XREF-REBOUND {i}: names {x}, absent from the target and now another item, and not declared "
                    "foreign"
                )
    for i in sorted(set(plan["annotations"]) | set(plan["target_own"])):
        if i not in T or len(T[i]) != 1:
            ann_bad.append(i)
    if ann_bad:
        bad.append(
            "the plan's annotations {} are not the ones the target's text needs {} (target_own {}; wrong: {})".format(
                sorted(plan["annotations"]),
                sorted(set(want_annot) | set(ann_bad)),
                sorted(plan["target_own"]),
                ", ".join(sorted(set(ann_bad))),
            )
        )
    for i in sorted(set(T)):
        if i in replayed:
            continue
        if i in want_annot and i in R and len(R[i]) == 1 and len(T[i]) == 1:
            r, t = R[i][0], T[i][0]
            if (
                norm(r["description"])
                != norm(t["description"]) + "\n\n" + want_annot[i]
            ):
                bad.append(
                    f"{i} description: not the target's description with the plan's annotation"
                )
            if want_annot[i] not in norm(r["body_md"]):
                bad.append(f"{i} body_md: the annotation is not in the rendered body")
            for c in ITEM_COLUMNS:
                if c not in ("description", "body_md", "last_modified") and norm(
                    r[c]
                ) != norm(t[c]):
                    bad.append(
                        f"{i} {c}: an annotated item differs from the target outside its description"
                    )
        elif R.get(i) != T[i]:
            bad.append(
                f"{i}: an item the landing must not touch differs from the target"
            )
        if OR.get(i) != OT.get(i):
            bad.append(
                f"{i}: obsolete_details differs from the target on an untouched item"
            )

    # round 10 (R9-6): the plan's duplicate-resolution rows meet the planner's rules again (dup_rule_errors),
    # every SHARED-PATH pair of the landing has a verdict, and every --supersede is backed
    want_lc, rows_ok = {}, []
    for row in plan["dup_resolutions"]:
        if not (
            isinstance(row, list)
            and len(row) == 4
            and all(isinstance(x, str) for x in row)
        ):
            bad.append(f"a --dup-resolution row of the plan does not parse: {row!r}")
            continue
        rows_ok.append(
            (
                f"plan dup-resolution row {row[0]}/{row[1]}: ",
                row[0],
                row[1],
                row[2],
                row[3],
            )
        )

    def dl_count(vid):
        return (
            len(
                re.findall(
                    r"(?m)^Duplicate check \(section 11\.4\.214\):",
                    norm(V[vid][0]["description"]),
                )
            )
            if len(V.get(vid, [])) == 1
            else 0
        )

    def t_text(tid):
        return (
            "\n".join(norm(T[tid][0][c]) for c in TEXT_REWRITE)
            if len(T.get(tid, [])) == 1
            else ""
        )

    bad.extend(dup_rule_errors(rows_ok, set(T), set(minted), sup, dl_count, t_text))
    decided = {(r_[1], r_[2]) for r_ in rows_ok} | set(sup.items())
    for vid, tid, name in shared_path_pairs(V, T, own, m, sup, prefix):
        if (vid, tid) not in decided:
            bad.append(
                f"SHARED-PATH {vid}: names {name}, which the target's open {tid} names too, and the plan gives the pair "
                "no verdict"
            )
    for _, vid, tid, verdict, reason in rows_ok:
        if verdict == "SAME-DEFECT" or vid not in minted or tid not in T:
            continue
        want_lc.setdefault(minted[vid], []).append((tid, verdict, reason))
    want_lc = {
        n: "Landing check (section 11.4.214) against target {}: {}.".format(
            plan["sha256"]["target"][:12],
            "; ".join(
                "{}: {}, {}".format(*x) for x in sorted(rows, key=lambda x: num(x[0]))
            ),
        )
        for n, rows in want_lc.items()
    }
    if want_lc != plan["landing_checks"]:
        bad.append(
            "the plan's landing checks are not the ones its --dup-resolution rows give"
        )
    for old in own:
        new = m.get(old)
        if old in sup:
            au = [x for x in plan["superseded"] if x.get("vehicle_id") == old]
            if (
                len(au) != 1
                or len(V[old]) != 1
                or au[0].get("title") != norm(V[old][0]["title"])
                or au[0].get("description") != norm(V[old][0]["description"])
            ):
                bad.append(
                    f"{old} -> {new}: the plan's audit copy of the superseded vehicle row is not the vehicle's"
                )
            continue
        if new is None or new not in R or len(R[new]) != 1 or len(V[old]) != 1:
            bad.append(f"{old} -> {new}: not one landed row")
            continue
        v, r = V[old][0], R[new][0]
        fset = fset_for([v])
        cols_exact = exact_all[:]
        if new in want_lc:
            lc = " " + want_lc[new]
            r = dict(r)
            lines_ = norm(r["description"]).split("\n")
            hit = [
                k
                for k, ln in enumerate(lines_)
                if ln.startswith("Duplicate check (section 11.4.214):")
            ]
            if len(hit) == 1 and lines_[hit[0]].endswith(lc):
                body_line = lines_[hit[0]]
                lines_[hit[0]] = body_line[: -len(lc)]
                r["description"] = "\n".join(lines_)
                r["body_md"] = norm(r["body_md"]).replace(body_line, lines_[hit[0]], 1)
            else:
                bad.append(
                    f"{new} description: the Duplicate check line does not end with the plan's landing check"
                )
        compare_row(new, v, r, fset, TEXT_REWRITE, cols_exact)
        same_text(new, "body_md", v["body_md"], r["body_md"], fset)
        if norm(r["created_at"]) != norm(v["created_at"]):
            known.append(
                "{} created_at: replay time {} (vehicle {}), not carried".format(
                    new, r["created_at"], v["created_at"]
                )
            )
        if OV.get(old) is not None or OR.get(new) is not None:
            check_od(new, OV.get(old), OR.get(new), m, fset, prefix, bad)
        check_history(old, new, HV, HB, HT, HR, bad, known, own_item=True)

    for hid, h in HT.items():
        if HR.get(hid) != h:
            bad.append(f"item_history row {hid} of the target changed or vanished")
    for t in OTHER_TABLES:
        if table_rows(cr, t) != table_rows(ct, t):
            bad.append(f"table {t} differs from the target")
    if a.require_segments:
        segs = {x[0] for x in cr.execute("select atm_id from doc_segments")}
        for i in sorted(replayed | set(m.values())):
            if i not in segs:
                bad.append(f"{i}: not in doc_segments (export not run?)")
    if not [i for i in T if i not in replayed]:
        raise Blind(
            "no untouched target item to compare (the control comparison saw nothing)"
        )
    return report(bad, known, len(m) + len(replayed), "REPLAY")


V_ANNOTATE = (
    "Foreign ids (provisional ids of an unlanded vehicle, named before this landing; not the items "
    "that hold these numbers after it): "
)


def check_body(i, v, b, t, r, tdiff, rv, fset, steps, same_text, bad):
    """body_md of a replayed base item, never KNOWN (round 6, R5-1). The oracle reads from the plan only which
    steps of the item re-render the body (a close, an update with --description); everything else it derives
    from the four databases. A target that left the item and its body alone: the landed body is the vehicle's.
    No re-render: the landed body is the target's outside the engine slots (target text is never rewritten).
    A re-render: the landed body is the vehicle's outside the slots and the template meta lines, unless the
    target changed the body outside the slots (then the target's text was lost, unless --resolve vehicle chose
    that). In every case the heading names the landed title and the Status line the landed status."""
    rerender = any(
        s.get("item") == i
        and (
            s.get("kind") == "close"
            or (
                s.get("kind") == "update"
                and any(str(x).startswith("--description=") for x in s.get("argv", []))
            )
        )
        for s in steps
    )
    t_body = unslotted(t["body_md"], i) != unslotted(b["body_md"], i)
    if not tdiff and norm(t["body_md"]) == norm(b["body_md"]):
        same_text(i, "body_md", v["body_md"], r["body_md"], fset)
    elif not rerender:
        if unslotted(r["body_md"], i) != unslotted(t["body_md"], i):
            bad.append(
                f"{i} body_md: the target's text outside the engine slots is not kept"
            )
    else:
        if t_body and not rv:
            bad.append(
                f"{i} body_md: a re-render replaced a body the target changed outside the engine slots"
            )
        same_text(
            i,
            "body_md",
            "\n".join(unslotted(v["body_md"], i, True)),
            "\n".join(unslotted(r["body_md"], i, True)),
            fset,
        )
    lines = body_lines(r["body_md"])
    heads = [x for x in lines if x.startswith((f"## {i} — ", f"## {i}. "))]
    if heads and heads[0] not in (
        "## {} — {}".format(i, norm(r["title"])),
        "## {}. {}".format(i, norm(r["title"])),
    ):
        bad.append(f"{i} body_md: the heading does not name the landed title")
    if (
        any(
            x.startswith("**Status:**")
            for x in body_lines(t["body_md"]) + body_lines(v["body_md"])
        )
        and "**Status:** " + norm(r["status"]) not in lines
    ):
        bad.append(
            "{} body_md: no Status line names the landed status {!r}".format(
                i, norm(r["status"])
            )
        )


def check_od(i, want, got, m, fset, prefix, bad):
    if (want is None) != (got is None):
        bad.append(
            "{} obsolete_details: present in {} only".format(
                i, "the vehicle" if want else "the landed database"
            )
        )
        return
    if want is None:
        return
    for c in ("since", "reason", "triple_check_evidence"):
        if norm(want[c]) != norm(got[c]):
            bad.append(
                f"{i} obsolete_details.{c}: landed {got[c]!r}, vehicle {want[c]!r}"
            )
    why = v_compare(
        norm(want["superseding_item"]), norm(got["superseding_item"]), m, fset, prefix
    )
    if why:
        bad.append(f"{i} obsolete_details.superseding_item: {why}")


def check_history(old, new, HV, HB, HT, HR, bad, known, own_item):
    v_new = [h for hid, h in sorted(HV.items()) if h["atm_id"] == old and hid not in HB]
    r_new = [h for hid, h in sorted(HR.items()) if h["atm_id"] == new and hid not in HT]
    if own_item and not any(h["event_type"] == "Opened" for h in r_new):
        bad.append(f"{new}: no Opened history row")
    v_ev = {
        norm(h["evidence_path"])
        for h in v_new
        if h["event_type"] in CLOSURE_EVENTS and norm(h["evidence_path"])
    }
    r_cl = [h for h in r_new if h["event_type"] in CLOSURE_EVENTS]
    for h in r_cl:
        if norm(h["evidence_path"]) not in v_ev:
            bad.append(
                "{}: landed closure row cites {!r}, which no vehicle closure row of {} cites".format(
                    new, h["evidence_path"], old
                )
            )
    v_last = {}
    for h in v_new:
        if h["event_type"] in CLOSURE_EVENTS | {"Reopened"}:
            v_last = h
    if v_last and v_last["event_type"] == "Reopened":
        r_ro = [h for h in r_new if h["event_type"] == "Reopened"]
        key = ("by", "on_date", "reason", "evidence_path")
        if not r_ro or tuple(norm(r_ro[-1][k]) for k in key) != tuple(
            norm(v_last[k]) for k in key
        ):
            bad.append(f"{new}: the last Reopened row does not match the vehicle's")
    elif v_last and not r_cl:
        bad.append(
            f"{new}: the vehicle closed {old} but the landed history has no closure row"
        )
    life_v = sum(1 for h in v_new if h["event_type"] in CLOSURE_EVENTS | {"Reopened"})
    life_r = sum(1 for h in r_new if h["event_type"] in CLOSURE_EVENTS | {"Reopened"})
    if life_v != life_r:
        known.append(
            f"{new}: lifecycle history rows vehicle {life_v}, landed {life_r} (history is not carried; M-14)"
        )


def report(bad, known, n, mode):
    for k in known:
        print("KNOWN " + k)
    for b in bad:
        print("MISMATCH " + b)
    print(
        f"RESULT: {'PASS' if not bad else 'FAIL'} mode={mode} items={n} mismatches={len(bad)} known={len(known)}"
    )
    return 1 if bad else 0


# ---------------------------------------------------------------- text files


def read_text_file(f):
    if f.endswith((".db", ".bundle")):
        raise Refusal(f"refusing a database or bundle file: {f}")
    try:
        with open(f, "rb") as h:
            raw = h.read()
    except OSError as e:
        raise Blind(f"file unreadable: {e}")
    if b"\0" in raw:
        raise Refusal(f"refusing a binary file: {f}")
    try:
        return raw.decode("utf-8")
    except UnicodeDecodeError as e:
        raise Blind(f"not UTF-8: {f}: {e}")


def cmd_rewrite(a):
    m, prefix = read_map(a.map)
    if a.write and not a.target_db:
        print(
            "remint_ids: --write needs --target-db (to find the ids the target also holds)",
            file=sys.stderr,
        )
        return 2
    declared = Foreign()
    for spec in a.own + a.foreign:
        declared.add_ids(spec, prefix)
    ambiguous = set()
    if a.target_db:
        t_ids = set(rows_by_id(ro(a.target_db)))
        ambiguous = {k for k in m if k in t_ids and not declared.has(num(k))}
    results, total = [], 0
    for f in a.files:
        text = read_text_file(f)
        foreign = Foreign()
        for spec in a.foreign:
            foreign.add_ids(spec, prefix)
        foreign.add_text(text, prefix)
        amb = frozenset(k for k in ambiguous if not foreign.has(num(k)))
        new, n = Rewriter(m, prefix, amb).text(text, foreign, f)
        results.append((f, n, new, text))
        total += n
    for (
        f,
        n,
        new,
        text,
    ) in results:  # every file is checked before the first one is written
        print(f"{f}\t{n}")
        if a.write and new != text:
            with open(f, "w", encoding="utf-8") as h:
                h.write(new)
    print(
        f"RESULT: {'WRITTEN' if a.write else 'DRY-RUN'} files={len(results)} replaced={total}"
    )
    return 0


def cmd_refs(a):
    m, prefix = read_map(a.map)
    # round 10 (R9-9): git runs without the repository-locating GIT_* variables (an ambient GIT_DIR would list
    # another repository's files), and the directory must be the top of its own repository: a directory that
    # is no repository, or one inside another repository, is BLIND, never a clean count of zero
    try:
        top = (
            subprocess.run(
                ["git", "-C", a.repo_root, "rev-parse", "--show-toplevel"],
                capture_output=True,
                check=True,
                env=git_env(),
            )
            .stdout.decode("utf-8", "surrogateescape")
            .strip()
        )
    except (OSError, subprocess.CalledProcessError) as e:
        raise Blind(f"{a.repo_root} is not a git repository: {e}")
    if os.path.realpath(top) != os.path.realpath(a.repo_root):
        raise Blind(f"{a.repo_root} is not the top of its repository (that is {top})")
    try:
        out = subprocess.run(
            ["git", "-C", a.repo_root, "ls-files", "-z"],
            capture_output=True,
            check=True,
            env=git_env(),
        ).stdout
    except (OSError, subprocess.CalledProcessError) as e:
        raise Blind(f"git ls-files failed in {a.repo_root}: {e}")
    files = [x.decode("utf-8", "surrogateescape") for x in out.split(b"\0") if x]
    if not files:
        raise Blind(f"no tracked file under {a.repo_root}")
    _, tok = id_patterns(prefix)
    counts = {"EVIDENCE": 0, "DATABASE": 0, "LIVE": 0}
    for f in sorted(files):
        full = os.path.join(a.repo_root, f)
        if f.endswith(".db"):
            cls = "DATABASE"
            if not f.endswith("workable_items.db"):
                continue
            print(f"{cls}\t{f}\t-")
            counts[cls] += 1
            continue
        try:
            with open(full, "rb") as h:
                raw = h.read()
        except OSError:
            continue
        if b"\0" in raw:
            continue
        text = raw.decode("utf-8", "replace")
        fo = Foreign()
        fo.add_text(text, prefix)
        hits = sorted(
            {
                t.group(0)
                for t in tok.finditer(text)
                if t.group(0) in m and not fo.has(num(t.group(0)))
            },
            key=num,
        )
        if not hits:
            continue
        cls = "EVIDENCE" if f.startswith("docs/qa/") else "LIVE"
        counts[cls] += 1
        print("{}\t{}\t{}".format(cls, f, ",".join(hits)))
    print(
        f"RESULT: REFS live={counts['LIVE']} evidence={counts['EVIDENCE']} database={counts['DATABASE']}"
    )
    return 0


def main(argv):
    ap = argparse.ArgumentParser(prog="remint_ids.py")
    sub = ap.add_subparsers(dest="cmd")
    p = sub.add_parser("plan")
    p.add_argument("--vehicle-db", required=True)
    p.add_argument("--base-db", required=True)
    p.add_argument("--target-db", required=True)
    p.add_argument("--prefix", default="CON")
    p.add_argument("--out", required=True)
    p.add_argument("--map-out")
    p.add_argument("--resolve", action="append", default=[])
    p.add_argument("--foreign", action="append", default=[])
    p.add_argument("--repo-root")
    p.add_argument("--no-fast-forward", action="store_true")
    p.add_argument("--supersede", action="append", default=[])
    p.add_argument("--annotate-foreign", action="append", default=[])
    p.add_argument("--target-own", action="append", default=[])
    p.add_argument("--dup-resolution")
    p = sub.add_parser("replay")
    p.add_argument("--plan", required=True)
    p.add_argument("--apply", action="store_true")
    p.add_argument("--engine")
    p.add_argument("--db")
    p = sub.add_parser("verify")
    p.add_argument("--plan", required=True)
    p.add_argument("--vehicle-db", required=True)
    p.add_argument("--base-db", required=True)
    p.add_argument("--target-db", required=True)
    p.add_argument("--db", required=True)
    p.add_argument("--require-segments", action="store_true")
    p = sub.add_parser("rewrite")
    p.add_argument("--map", required=True)
    p.add_argument("--write", action="store_true")
    p.add_argument("--target-db")
    p.add_argument("--foreign", action="append", default=[])
    p.add_argument("--own", action="append", default=[])
    p.add_argument("files", nargs="+")
    p = sub.add_parser("refs")
    p.add_argument("--map", required=True)
    p.add_argument("--repo-root", required=True)
    try:
        a = ap.parse_args(argv)
    except SystemExit as e:
        return 2 if e.code else 0
    if not a.cmd:
        ap.print_usage(sys.stderr)
        return 2
    try:
        return {
            "plan": cmd_plan,
            "replay": cmd_replay,
            "verify": cmd_verify,
            "rewrite": cmd_rewrite,
            "refs": cmd_refs,
        }[a.cmd](a)
    except Refusal as e:
        print(f"REFUSED: {e}", file=sys.stderr)
        return 1
    except Blind as e:
        print(f"BLIND: {e}", file=sys.stderr)
        return 3
    except (sqlite3.Error, OSError) as e:
        print(f"BLIND: {type(e).__name__}: {e}", file=sys.stderr)
        return 3


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
