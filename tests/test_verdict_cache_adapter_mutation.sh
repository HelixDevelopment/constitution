#!/usr/bin/env bash
# tests/test_verdict_cache_adapter_mutation.sh -- paired mutations (section 1.1) of scripts/full_suite/verdict_cache_adapter.py and of
# its hook in scripts/full_suite/run_full_suite.py (CON-PENDING-CACHE-ADAPTER). Each mutant is applied ONCE to a COPY; the matching
# test (tests/test_verdict_cache_adapter.py via ADAPTER_PATH, or tests/test_run_full_suite_cache_adapter.sh via ENGINE_ROOT) must then
# FAIL. A mutant that survives is a FAIL of this test. The control run (no mutation) must pass first.
# EVIDENCE CLASS  gate-logic only (section 11.4.289). EXIT 0 every mutant killed, 1 a mutant survived or the control failed, 2 setup error.
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd) || exit 2
T=$(mktemp -d) || exit 2
: "${T:?}"
. "$HERE/scripts/lib/safe_rm.sh" || exit 2
cleanup() { TMPDIR="$(dirname "$T")" safe_rm_rf "${T:?}" >/dev/null 2>&1; }
trap cleanup EXIT
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "ok   $1"; }
ko(){ fail=$((fail+1)); echo "FAIL $1"; }
E=$T/eng
mkdir -p "$E/scripts/fastcycle/gates" "$E/tests"
cp "$HERE/scripts/run_full_suite.sh" "$E/scripts/"
cp -r "$HERE/scripts/full_suite" "$E/scripts/full_suite"; rm -rf "$E/scripts/full_suite/__pycache__"
cp -r "$HERE/scripts/lib" "$E/scripts/lib"
cp "$HERE/scripts/fastcycle/gates/verdict_cache.py" "$E/scripts/fastcycle/gates/"
cp "$HERE/tests/test_verdict_cache_adapter.py" "$E/tests/"
ADP=$E/scripts/full_suite/verdict_cache_adapter.py; ENGPY=$E/scripts/full_suite/run_full_suite.py
mutate() { # file old new : replace exactly one occurrence
  python3 - "$1" "$2" "$3" <<'PY' || return 2
import sys
p,a,b=sys.argv[1:4]; s=open(p).read()
if s.count(a)!=1: sys.exit("mutation target count %d: %r" % (s.count(a), a))
open(p,"w").write(s.replace(a,b))
PY
}
# control
nice -n 15 env ADAPTER_PATH="$ADP" python3 -I "$E/tests/test_verdict_cache_adapter.py" >"$T/c1" 2>&1 && ok "control: unit tests pass on the unmutated copy" || { ko "control unit tests"; tail -5 "$T/c1"; exit 1; }
nice -n 15 env ENGINE_ROOT="$E" bash "$HERE/tests/test_run_full_suite_cache_adapter.sh" >"$T/c2" 2>&1 && ok "control: engine test passes on the unmutated copy" || { ko "control engine test"; tail -5 "$T/c2"; exit 1; }
orig_adp=$T/adp.orig; orig_eng=$T/eng.orig; cp "$ADP" "$orig_adp"; cp "$ENGPY" "$orig_eng"
verdict_of() { # name rc : rc 0 = survived; 124/137 = timeout = INCONCLUSIVE (a mutant is killed by a failed assertion, never by a clock), except a mutant
  # that is meant to hang (F2a: the lock wait becomes unbounded), where the timeout IS the observable effect (P2, review r3)
  case "$2" in
    0) ko "$1: SURVIVED";;
    124|137) if [[ "$1" == F2a* ]]; then ok "$1: killed (hang, by design)"; else ko "$1: INCONCLUSIVE (timeout rc $2; not counted as a kill)"; fi;;
    *) ok "$1: killed (rc $2)";;
  esac; }
unit_mut() { # name old new   (MUT_ONLY=regex runs a subset; a hang counts as killed after 120 s)
  [ -n "${MUT_ONLY:-}" ] && ! [[ "$1" =~ $MUT_ONLY ]] && return
  cp "$orig_adp" "$ADP"
  mutate "$ADP" "$2" "$3" || { ko "$1: mutation did not apply"; return; }
  nice -n 15 timeout -k 5 120 env ADAPTER_PATH="$ADP" python3 -I "$E/tests/test_verdict_cache_adapter.py" >"$T/m" 2>&1; verdict_of "$1" $?
  cp "$orig_adp" "$ADP"; }
eng_mut() { # name old new [old2 new2]
  [ -n "${MUT_ONLY:-}" ] && ! [[ "$1" =~ $MUT_ONLY ]] && return
  cp "$orig_eng" "$ENGPY"
  mutate "$ENGPY" "$2" "$3" || { ko "$1: mutation did not apply"; return; }
  if [ $# -ge 5 ]; then mutate "$ENGPY" "$4" "$5" || { ko "$1: second mutation did not apply"; return; }; fi
  nice -n 15 timeout -k 5 300 env ENGINE_ROOT="$E" bash "$HERE/tests/test_run_full_suite_cache_adapter.sh" >"$T/m" 2>&1; verdict_of "$1" $?
  cp "$orig_eng" "$ENGPY"; }
unit_mut "M1 key ignores a declared input's content" 'obs.append({"path": os.path.normpath(rel), "sha256": digest(full, self.root)})' 'obs.append({"path": os.path.normpath(rel), "sha256": "x"})'
unit_mut "M2 shadow can change the exit status (verify_failure ignores the mode)" 'if self.mode != "verify":
            return None
        why = []' 'why = []'
unit_mut "M3 undeclared inputs are keyed instead of unknown" 'if not isinstance(ins, list):' 'ins = ins or []
            if False:'
unit_mut "M4 a SKIP is stored" 'STORED = ("PASS", "FAIL")' 'STORED = ("PASS", "FAIL", "SKIP", "ERROR")'
unit_mut "M5 chain link hash not checked" 'or _entry_hash(prev, e) != h:' ':'
unit_mut "M6 chain head not checked" 'if hseq == n and hh == prev:' 'if True:'
unit_mut "M7 verify ignores a disagreement" 'if self.disagree:
            why.append(f"{self.disagree} cached' 'if False:
            why.append(f"{self.disagree} cached'
unit_mut "M8 tool version not part of the key" '"tool_versions": {runner: ver, "keyschema": "2"}' '"tool_versions": {runner: "x", "keyschema": "2"}'
unit_mut "M9 a tampered store still answers lookups" 'return self.latest.get(key) if self.ok else None' 'return self.latest.get(key)'
unit_mut "M10 a renamed file in a declared directory is invisible" 'h.update(n.encode("utf-8", "surrogateescape") + b"\0" + digest(os.path.join(p, n), root, follow, _seen).encode() + b"\0")' 'h.update(digest(os.path.join(p, n), root, follow, _seen).encode() + b"\0")'
unit_mut "M11 unknown tool version is keyed" 'if not ver:
            return None, "unknown:tool-version-unresolved"' 'ver = ver or "none"'
unit_mut "M12 a disagreement overwrites the cached entry" 'not (hit and rec["agree"] is False)' 'True'
unit_mut "S12a an input change does not make a unit would-run" 'if any(self._covers(i, c) for i in touch for c in self.changed):' 'if False:'
unit_mut "S12b a unit's own script change is ignored" 'if any(self._covers(i, c) for i in script for c in self.changed):' 'if False:'
unit_mut "S12c a unit with no map entry is would-skip" 'if not isinstance(ent, dict) or ent.get("uncacheable") or not isinstance(ent.get("inputs"), list):' 'if False:
            ent = ent or {}'
unit_mut "S12d verify ignores an affected-set disagreement" 'if self.affected_disagree:
            why.append' 'if False:
            why.append'
unit_mut "S12e a prefix-lookalike directory counts as inside" 'return changed == n or changed.startswith(n + os.sep) or n.startswith(changed + os.sep)' 'return changed == n or changed.startswith(n)'
unit_mut "S12j an ancestor of a declared input (pointer bump) is not a change" 'return changed == n or changed.startswith(n + os.sep) or n.startswith(changed + os.sep)' 'return changed == n or changed.startswith(n + os.sep)'
unit_mut "S12k the whole-repo input is never covered" 'if n == ".":
            return True' 'if n == ".":
            return False'
unit_mut "S12l a non-string or root-escaping input is accepted" 'if not all(isinstance(x, str) and x and self._inside_root(x) for x in paths):' 'if False:'
unit_mut "S12m the mutants are ignored" 'paths = list(ent["inputs"]) + muts' 'paths = list(ent["inputs"])'
unit_mut "S12n an uncacheable entry is predicted would-skip" 'ent.get("uncacheable") or not isinstance(ent.get("inputs"), list):' 'not isinstance(ent.get("inputs"), list):'
unit_mut "S12o the exact-file match is dropped" 'return changed == n or changed.startswith(n + os.sep) or n.startswith(changed + os.sep)' 'return changed.startswith(n + os.sep) or n.startswith(changed + os.sep)'
unit_mut "S12p a non-list mutants value is accepted" 'if not isinstance(muts, list):
            return "would-run", "inputs-unknown"' 'if False:
            return "would-run", "inputs-unknown"'
unit_mut "S12q a prediction fault drops the unit record" 'except Exception:  # noqa: BLE001 -- a prediction fault must never drop the unit'"'"'s record' 'except KeyError:  # noqa: BLE001 -- a prediction fault must never drop the unit'"'"'s record'
unit_mut "S12f a fresh FAIL on a would-skip unit is agreed" 'rec["affected_agree"] = verdict == "PASS"' 'rec["affected_agree"] = True'
unit_mut "R1 symlink escape check off" 'if not _inside_root(real, root):' 'if False:'
unit_mut "R2 untracked files dropped from the git fallback" '"--cached", "--others", "--exclude-standard"' '"--cached"'
unit_mut "R3 args not in the key" '"\x1e".join(u.get("args") or [])' '""'
unit_mut "R4 unit id not in the key" '"gate_id": u["id"] + "\x1e"' '"gate_id": "" + "\x1e"'
unit_mut "R5 no file lock" 'fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                return True' 'return True'
unit_mut "R7 unreadable map treated as empty" 'if self.imap is None:
            return None, "unknown:map-unreadable"' 'if self.imap is None:
            self.imap = {"units": {}}'
unit_mut "R8 key recomputed after the unit ran" 'key, basis = self.compute_key(u)
            hit = self.store.lookup(key) if key else None
            with self._lock:
                self._pending[u["id"]] = (key, basis, hit)' 'with self._lock:
                self._pending[u["id"]] = (None, "late", None)'
unit_mut "F3a head read after the chain (false tamper)" 'if n > hseq and (entries[hseq - 1]["hash"] if hseq else GENESIS) == hh' 'if False and (entries[hseq - 1]["hash"] if hseq else GENESIS) == hh'
unit_mut "F3b a stray extra entry past the head is accepted" ' and _is_batch_prefix(entries[hseq:]):' ':'
unit_mut "Q1a (own) a tail that does not start at its batch's first entry is accepted" 'if e["batch"] != [bid, i, size] or not isinstance(size, int):' 'if e["batch"][0] != bid:'
unit_mut "Q1b (own) a tail longer than its batch is accepted" 'return len(tail) <= size' 'return True'
unit_mut "Q1c (own) tails of different batches are accepted" 'if e["batch"] != [bid, i, size] or not isinstance(size, int):' 'if e["batch"][1:] != [i, size]:'
unit_mut "Q3 (own) only a lock timeout counts the batch as discarded" 'if len(buf) > written and (not self.store.ok or self.store.fault):' 'if len(buf) > written and (not self.store.ok or (self.store.fault and "lock timeout" in self.store.fault)):'
unit_mut "Q5/O1 (reviewer) head written before the chain" 'data = b"".join(lines)
                    with open(cp, "ab") as fh:' 'data = b"".join(lines)
                    self._write_head(new[-1]["seq"], new[-1]["hash"])
                    with open(cp, "ab") as fh:'
unit_mut "Q1d/O2 (reviewer) batch entries are not linked to each other" 'prev = body["hash"]
                        seen[key] = body' 'seen[key] = body'
unit_mut "Q4 (own) the interrupted-seal record says the entries are dropped" 'entries not "
                             "confirmed stored (any already in chain.jsonl are completed by the next writer)' 'entries dropped"
                             "'
unit_mut "F4a exec bit dropped from the digest" 'return "F%o:" % (st.st_mode & 0o111) + _sha_file(p)' 'return "F0:" + _sha_file(p)'
unit_mut "F4b a symlink target is not followed" 'if not follow:
            return "L:"' 'if True:
            return "L:"'
unit_mut "F4c a missing declared input is keyed" 'raise Unknown(f"missing or unreadable: {type(ex).__name__}")' 'return "missing"'
unit_mut "F4d an unreadable directory is keyed" 'raise Unknown(f"unreadable directory: {type(ex).__name__}")' 'names = []'
unit_mut "F5 agreeing re-runs are appended again" 'if cur is not None and cur["verdict"] == verdict:
                            continue' 'if False:
                            continue'
unit_mut "F2a lock wait is unbounded" 'if time.time() >= end:
                    return False' 'if False:
                    return False'
unit_mut "F2b a store fault raises out of append" 'self.fault = f"{type(ex).__name__}: {str(ex)[:120]}"
            return 0' 'raise'
unit_mut "F1 verify_failure never reports a tampered store" 'if not self.store.ok:
            why.append("store tampered' 'if False:
            why.append("store tampered'
unit_mut "RD (reviewer) the interrupted batch is not finished before the next append" 'if partial:  # finish the interrupted append' 'if False:  # finish the interrupted append'
unit_mut "RI (reviewer) the head hash is not compared when a tail exists" '(entries[hseq - 1]["hash"] if hseq else GENESIS) == hh and _is_batch_prefix' 'True and _is_batch_prefix'
unit_mut "RI2 (own) head 0 accepts any hash" '(entries[hseq - 1]["hash"] if hseq else GENESIS) == hh and' '(entries[hseq - 1]["hash"] if hseq else hh) == hh and'
unit_mut "RK (reviewer) a store found tampered under the lock is not latched" 'self.ok, self.why = False, why
                            return 0' 'return 0'
unit_mut "R3 _size moves before the head write (a failed head write corrupts the next append)" '                    self._write_head(new[-1]["seq"], new[-1]["hash"])  # a stop between the chain write and this is a recoverable partial append
                    self._size += len(data)' '                    self._size += len(data)
                    self._write_head(new[-1]["seq"], new[-1]["hash"])  # a stop between the chain write and this is a recoverable partial append'
unit_mut "R5 nan/inf lock timeout accepted" 'return f if math.isfinite(f) and f >= 0 else default' 'return f'
unit_mut "R5b (own) a negative lock timeout accepted" 'return f if math.isfinite(f) and f >= 0 else default' 'return f if math.isfinite(f) else default'
eng_mut "M13 hook: the verify failure is not decided before the RESULT line" 'if cache_fail:  # CACHE-ADAPTER hook: the RESULT line and the exit status must agree' 'if False:  # CACHE-ADAPTER hook: the RESULT line and the exit status must agree'
eng_mut "S12g release path accepts --cache / --affected-base" 'if heavy and (cache_mode != "off" or affected_base):' 'if False:'
eng_mut "S12h --affected-base alone is accepted" 'if affected_base and cache_mode == "off":' 'if False:'
eng_mut "S12r renames are followed (the old path of a rename is lost)" '"--name-only", "--no-renames", "--ignore-submodules=none", "-z"' '"--name-only", "--ignore-submodules=none", "-z"'
eng_mut "S12i untracked files are not part of the changed set" '+ git(root, "ls-files", "-o", "--exclude-standard", "-z").split("\0")' '+ []'
unit_mut "R2a (round 2) symlink hops are not followed" 'stack.append(os.path.normpath(os.path.join(new, *parts[i + 1:])))' 'pass'
unit_mut "R2c (round 2) an absent or dangling input is not would-run" 'if not os.path.exists(os.path.join(self.root, lex)):
                return None' 'if False:
                return None'
unit_mut "R2d (round 2) a symlink leaving the root is followed" 'if real != rroot and not real.startswith(rroot + os.sep):
                return None' 'if False:
                return None'
unit_mut "R2e (round 2) the unit script is compared by equality only (a submodule pointer bump over it is missed)" 'if any(self._covers(i, c) for i in script for c in self.changed):' 'if os.path.normpath(u["path"]) in self.changed:'
unit_mut "R2f (round 2) an empty inputs list is would-skip" 'if not ent["inputs"]:' 'if False:'
unit_mut "R2g (round 2) an absent declared input is skipped over" 'if t is None:
                return "would-run", "input-missing"' 'if t is None:
                continue'
unit_mut "R2h (round 2) an absent unit script is treated as untouched" 'if script is None:
            return "would-run", "inputs-unknown"' 'if script is None:
            script = frozenset()'
eng_mut "R2j (round 2) core.fileMode is taken from the work tree config" '"-c", "core.fileMode=true", "diff"' '"diff"'
eng_mut "R2k (round 2) the changed set honours submodule.<name>.ignore of the config" '"--no-renames", "--ignore-submodules=none", "-z"' '"--no-renames", "-z"'
eng_mut "R2m (round 2) the release path refusal does not cover --affected-base alone" 'if heavy and (cache_mode != "off" or affected_base):' 'if heavy and cache_mode != "off":'
eng_mut "M14 hook: after_unit never called" '            CACHE_AD.after_unit(u, verdict, reason, logsha)' '            pass'
eng_mut "M15 hook: --cache use accepted" 'if cache_mode not in ("off", "shadow", "verify"):' 'if cache_mode not in ("off", "shadow", "verify", "use"):'
eng_mut "M16 hook: off still writes (adapter loaded as shadow)" 'if mode == "off":
        return _Off()' 'if False:
        return _Off()' 'return mod.make_adapter(mode, root, cd, outdir)' 'return mod.make_adapter("shadow", root, cd, outdir)'
eng_mut "F2c hook: a cache dir inside the root is accepted" 'if rc_ == rr_ or rc_.startswith(rr_ + os.sep) or rr_.startswith(rc_ + os.sep):' 'if False:'
eng_mut "F2d hook: an adapter load fault is not contained" '        return mod.make_adapter(mode, root, cd, outdir)
    except Exception as ex:  # noqa: BLE001' '        return mod.make_adapter(mode, root, cd, outdir)
    except KeyboardInterrupt as ex:  # noqa: BLE001'
unit_mut "N1a after_unit appends at once (no buffer)" 'self._buffer.append((key, u["id"], verdict, log_sha))  # N1: appended by seal(True), never here' 'self.store.append(key, u["id"], verdict, log_sha, self.run_id)'
unit_mut "N1b seal(False) still stores" 'if not clean:
                self.discarded' 'if False:
                self.discarded'
unit_mut "N3 lock timeout not latched" 'if len(buf) > written and (not self.store.ok or self.store.fault):' 'if len(buf) > written and not self.store.ok:'
eng_mut "N1c hook: seal always clean" 'CACHE_AD.seal(not interrupted and not id_changed and tree_end == tree)' 'CACHE_AD.seal(True)'
eng_mut "N1d hook: identity change ignored by seal" 'CACHE_AD.seal(not interrupted and not id_changed and tree_end == tree)' 'CACHE_AD.seal(not interrupted and tree_end == tree)'
eng_mut "N1e hook: tree change ignored by seal" 'CACHE_AD.seal(not interrupted and not id_changed and tree_end == tree)' 'CACHE_AD.seal(not interrupted and not id_changed)'
eng_mut "N1f hook: interrupt ignored by seal" 'CACHE_AD.seal(not interrupted and not id_changed and tree_end == tree)' 'CACHE_AD.seal(not id_changed and tree_end == tree)'
eng_mut "N4a pool seam: before_unit moved from start_unit to commit (key taken after the unit)" '            CACHE_AD.before_unit(u)  # CACHE-ADAPTER hook: parent side, key from the inputs BEFORE the unit starts
' '' '                emit(u, verdict, reason, source, rc, secs, leaked, env_names, counts, logrel, logsha)
                CACHE_AD.after_unit(' '                CACHE_AD.before_unit(u)
                emit(u, verdict, reason, source, rc, secs, leaked, env_names, counts, logrel, logsha)
                CACHE_AD.after_unit('
eng_mut "N4b pool seam: after_unit moved to start_unit (stored before the unit ran)" '                CACHE_AD.after_unit(u, verdict, reason, logsha)  # CACHE-ADAPTER hook: parent side, at commit, record only' '                pass' '            CACHE_AD.before_unit(u)  # CACHE-ADAPTER hook: parent side, key from the inputs BEFORE the unit starts' '            CACHE_AD.before_unit(u)
            CACHE_AD.after_unit(u, "PASS", "", "")'
eng_mut "P5 pool seam: before_unit moved to just after pool.start (key races with the unit)" '            CACHE_AD.before_unit(u)  # CACHE-ADAPTER hook: parent side, key from the inputs BEFORE the unit starts
' '' '            running[k] = u' '            CACHE_AD.before_unit(u)
            running[k] = u'
unit_mut "P1a seal does not stop on an interrupt" 'except KeyboardInterrupt:
                # P1' 'except ZeroDivisionError:
                # P1'
unit_mut "P1b seal writes one entry per lock and fsync pair" 'written = self.store.append_many(buf, self.run_id)  # one lock, one fsync (P1)' 'written = sum(self.store.append_many([b], self.run_id) for b in buf)'
unit_mut "P1c batch appends are not deduplicated within the batch" 'cur = seen.get(key) or self.latest.get(key)' 'cur = self.latest.get(key)'
eng_mut "P1e hook: an interrupted seal is not reported as an interrupted run (RESULT PASS, exit 0)" 'if CACHE_AD.seal(not interrupted and not id_changed and tree_end == tree) == "interrupted":' 'if False and CACHE_AD.seal(not interrupted and not id_changed and tree_end == tree) == "interrupted":'
# P1d: both the adapter catch and the engine backstop removed -> the interrupt reaches the engine uncaught: no RESULT line
if [ -z "${MUT_ONLY:-}" ] || [[ "P1d" =~ $MUT_ONLY ]]; then
  cp "$orig_adp" "$ADP"; cp "$orig_eng" "$ENGPY"
  if mutate "$ADP" 'except KeyboardInterrupt:
                # P1' 'except ZeroDivisionError:
                # P1' && mutate "$ENGPY" '    except KeyboardInterrupt:  # backstop (r3 P1)' '    except ZeroDivisionError:  # backstop (r3 P1)'; then
    nice -n 15 timeout -k 5 300 env ENGINE_ROOT="$E" bash "$HERE/tests/test_run_full_suite_cache_adapter.sh" >"$T/m" 2>&1; verdict_of "P1d no interrupt handling in seal or in the engine" $?
  else ko "P1d: mutation did not apply"; fi
  cp "$orig_adp" "$ADP"; cp "$orig_eng" "$ENGPY"
fi
echo "passed=$pass failed=$fail"
[ "$fail" = 0 ]
