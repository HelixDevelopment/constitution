# Workable-items engine: state read before `db.Begin()` in `update` and `reopen` (lost update)

**Revision:** 2
**Last modified:** 2026-12-18T06:30:45Z

Found by the round-5 review of the path-masking verb (CON-584), 2026-12-18. The masking verb is fixed in
this change (its plan is read inside the write transaction, which takes the write lock at BEGIN). The same
class exists on main in `scripts/workable-items/cmd/workable-items/mutate.go`, in `update` and `reopen`:
the item state is loaded before `db.Begin()`, so an edit committed by another process in between is
overwritten by the value computed from the older read. Not fixed here (out of scope of the masking item).

- UNFILED - owed (Bug): `update` and `reopen` read item state outside the transaction that writes it;
  fix = load state inside the transaction (`_txlock=immediate` handle or a first write statement), with a
  RED test that commits a concurrent edit between the load and the write (idea: `maskBeforeWrite` seam and
  `TestMaskAccountPathsKeepsAConcurrentEdit` in `mask_account_paths_test.go`).
- Class enumeration for the masking verb (control-needled grep over the verb): every read that decides a
  write is inside the transaction; the report-only plan and the migrations run before it by design.
