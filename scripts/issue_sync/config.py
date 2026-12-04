"""Config loader and validator for .workable-items-sync.yaml (anchor 11.4.300(A)). Fail-closed: any problem is an error string;
a missing file means the mechanism is OFF (default-OFF), never an error.

Config loader and validator for .workable-items-sync.yaml (anchor 11.4.300(A)).

Purpose:
  Reads the one declaration that turns the mirror on and safe, and REFUSES anything it
  cannot read unambiguously. Fail-closed by construction: every problem becomes an
  error string, an invalid declaration is never an enabled one, and a missing file
  means the mechanism is OFF (default-OFF), never an error.

Usage:
  Library
  no CLI. `load(path)` -> `(config, errors)`
  `validate(raw)` -> the same pair
  from an already-parsed mapping. `mode.py` and the CLI both go through this loader, so
  a hook and the engine can never disagree about what a config says.

Inputs:
  A path to a YAML file whose keys are exactly `enabled`, `scope`, `mode`, `trackers`,
  `visibility_policy`, `interval_hours`, `mirrors`, `inbound`, `docs_chain`,
  `token_vars` and `apply_decision`.

Outputs:
  The merged config (defaults filled in) plus a list of error strings. `enabled` is a
  real boolean
  `mode` is `dry-run` or `apply`
  `interval_hours` is 1..24
  `visibility_policy` must be `owning-repo`
  `token_vars` holds variable NAMES only.

Side-effects:
  Reads one file. Never writes, never contacts a host, never prints.

Dependencies:
  PyYAML through a private `SafeLoader` subclass
  `issue_sync.redact` (a token value
  pasted where a host name belongs is caught).

Cross-references:
  docs/scripts/config.md
  docs/scripts/mode.md
  docs/scripts/issue_sync.md
  Constitution.md 11.4.300(A), 11.4.300(H).
"""
import re

import yaml

from . import redact


class _StrictLoader(yaml.SafeLoader):
    """SafeLoader that (1) refuses a duplicate mapping key (plain safe_load lets the last one win silently) and (2) reads only true/false as
    booleans: YAML 1.1 yes/no/on/off/y/n stay STRINGS, so `enabled: yes` is a validation error, never a silent ON."""


_StrictLoader.yaml_implicit_resolvers = {k: [(t, r) for t, r in v if t != "tag:yaml.org,2002:bool"] for k, v in yaml.SafeLoader.yaml_implicit_resolvers.items()}
_StrictLoader.add_implicit_resolver("tag:yaml.org,2002:bool", re.compile(r"^(?:true|True|TRUE|false|False|FALSE)$"), list("tTfF"))

# The safety of `yaml.load(..., Loader=_StrictLoader)` below rests ENTIRELY on _StrictLoader being a
# yaml.SafeLoader subclass — that is what refuses arbitrary object construction. An audit rule cannot see
# through a class relationship, so the invariant is ASSERTED here instead of asserted in a comment: if a
# future edit rebases this loader on yaml.Loader, the module fails to import rather than silently making
# every config file a code-execution vector.
assert issubclass(_StrictLoader, yaml.SafeLoader), (
    "_StrictLoader MUST subclass yaml.SafeLoader; yaml.load is only safe through a safe loader")


def _no_dup_mapping(loader, node, deep=False):
    loader.flatten_mapping(node)
    seen = set()
    for knode, _ in node.value:
        key = loader.construct_object(knode, deep=True)
        try:
            dup = key in seen
            seen.add(key)
        except TypeError:
            raise yaml.constructor.ConstructorError(None, None, "unhashable mapping key", knode.start_mark) from None
        if dup:
            raise yaml.constructor.ConstructorError(None, None, "duplicate key", knode.start_mark)
    return yaml.SafeLoader.construct_mapping(loader, node, deep)


_StrictLoader.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, _no_dup_mapping)

DEFAULTS = {
    "enabled": False, "scope": {"recursive": False}, "mode": "dry-run", "trackers": [], "visibility_policy": "owning-repo",
    "interval_hours": 24, "mirrors": {}, "inbound": {"enabled": False, "assignees": []}, "docs_chain": {"context": "issues-sync"}, "token_vars": {},
}
_NAME = re.compile(r"^[A-Z][A-Z0-9_]{0,63}$")
_KEYS = set(DEFAULTS) | {"apply_decision"}


def _merge(base, over):
    out = {}
    for k, v in base.items():
        out[k] = dict(v) if isinstance(v, dict) else (list(v) if isinstance(v, list) else v)
    for k, v in over.items():
        if isinstance(out.get(k), dict) and isinstance(v, dict) and k != "token_vars":
            out[k] = {**out[k], **v}
        else:
            out[k] = v
    return out


def validate(raw):
    errs = []
    if not isinstance(raw, dict):
        return ["top level must be a mapping"]
    for k in raw:
        if k not in _KEYS:
            errs.append(f"unknown key: {k}")
    cfg = _merge(DEFAULTS, {k: v for k, v in raw.items() if k in _KEYS})
    if not isinstance(cfg["enabled"], bool):
        errs.append("enabled must be a boolean")
    if not isinstance(cfg["scope"], dict) or set(cfg["scope"]) - {"recursive"} or not isinstance(cfg["scope"].get("recursive"), bool):
        errs.append("scope must be {recursive: bool}")
    if cfg["mode"] not in ("dry-run", "apply"):
        errs.append("mode must be dry-run or apply")
    if "apply_decision" in cfg or (cfg["mode"] == "apply" and cfg["enabled"] is True):
        ad = cfg.get("apply_decision")      # type-checked in EVERY mode, not only when apply is on
        if not isinstance(ad, str) or not ad.strip():
            errs.append("apply_decision must be a non-empty string (relative path of the tracked recorded operator decision)" if "apply_decision" in cfg
                        else "mode apply requires apply_decision (path of the tracked recorded operator decision)")
        elif ad.startswith(("/", "\\")) or re.match(r"^[A-Za-z]:", ad) or "\x00" in ad or ".." in re.split(r"[\\/]+", ad):
            errs.append("apply_decision must be a relative path inside the repository (no absolute path, no '..')")
    if not (isinstance(cfg["trackers"], list) and all(isinstance(t, str) and t for t in cfg["trackers"])):
        errs.append("trackers must be a list of non-empty strings")
    elif any(not re.match(r"^[A-Za-z0-9][A-Za-z0-9.-]*$", t) or redact.scan({"v": t}) for t in cfg["trackers"]):
        errs.append("trackers must be bare host names (no URL, no credentials)")
    mi = cfg["mirrors"]
    if not isinstance(mi, dict):
        errs.append("mirrors must be a mapping HOST/OWNER/REPO -> HOST/OWNER/REPO (mirror -> the owning repository it mirrors)")
    else:
        for k, v in mi.items():
            if not all(isinstance(x, str) and re.match(r"^[A-Za-z0-9][A-Za-z0-9.-]*/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", x) and not redact.scan({"v": x}) for x in (k, v)):
                errs.append(f"mirrors entries must be HOST/OWNER/REPO strings (no URL, no credentials): {k}")
    if cfg["visibility_policy"] != "owning-repo":
        errs.append("visibility_policy must be owning-repo")
    ih = cfg["interval_hours"]
    if isinstance(ih, bool) or not isinstance(ih, int) or not 1 <= ih <= 24:
        errs.append("interval_hours must be an integer 1..24")
    inb = cfg["inbound"]
    if not isinstance(inb, dict) or set(inb) - {"enabled", "assignees"} or not isinstance(inb.get("enabled"), bool) \
            or not isinstance(inb.get("assignees"), list) or not all(isinstance(a, str) for a in inb.get("assignees", [])):
        errs.append("inbound must be {enabled: bool, assignees: [str]}")
    dc = cfg["docs_chain"]
    if not isinstance(dc, dict) or set(dc) - {"context"} or not isinstance(dc.get("context"), str) or not dc.get("context"):
        errs.append("docs_chain must be {context: str}")
    tv = cfg["token_vars"]
    if not isinstance(tv, dict):
        errs.append("token_vars must be a mapping host -> [NAMES]")
    else:
        for host, names in tv.items():
            if not isinstance(names, list) or not names:
                errs.append(f"token_vars[{host}] must be a non-empty list of variable NAMES")
                continue
            for n in names:
                if not isinstance(n, str) or not _NAME.match(n) or redact.scan({"v": n}) or re.match(r"^(AKIA|AIZA|SG_|XOX)", n):
                    errs.append(f"token_vars[{host}] holds a value that is not a variable NAME (names only, never values)")
    if errs:
        return _merge(DEFAULTS, {}), errs   # fail closed: an invalid declaration is never an enabled one
    return cfg, errs


def load(path):
    """Return (config, errors). A missing file is the default-OFF config with no errors."""
    try:
        with open(path) as f:
            # Drive the SafeLoader subclass DIRECTLY rather than through yaml.load(..., Loader=...).
            # `yaml.load` is unsafe-BY-DEFAULT (it will construct arbitrary objects if handed the wrong
            # loader), so its mere presence is worth removing: this is the identical code path — a loader
            # instance, one document, dispose — with the unsafe entry point gone. Safety rests on the
            # `issubclass(_StrictLoader, yaml.SafeLoader)` invariant asserted at import above.
            loader = _StrictLoader(f)
            try:
                raw = loader.get_single_data()
            finally:
                loader.dispose()
    except FileNotFoundError:
        return _merge(DEFAULTS, {}), []
    except yaml.constructor.ConstructorError as e:
        return _merge(DEFAULTS, {}), ["cannot read config: %s" % (e.problem or "invalid YAML")]
    except (OSError, yaml.YAMLError) as e:
        return _merge(DEFAULTS, {}), [f"cannot read config: {type(e).__name__}"]
    if raw is None:
        raw = {}
    res = validate(raw)
    if isinstance(res, list):
        return _merge(DEFAULTS, {}), res
    return res
