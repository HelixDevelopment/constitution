# source_hash.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-19 |
| Last modified | 2026-12-19T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)

## Overview
The one formula of `scripts/workable-items/bin/.source.sha256` (review gm_s4 N2). It hashes every `*.go`, `go.mod`, `go.sum` and `cmd/workable-items/schema_embed.sql` (the file `db.go` embeds with `go:embed`; the earlier formula missed it) under `scripts/workable-items`, with `bin/` excluded and files sorted under `LC_ALL=C`.

## Prerequisites
bash, find, sort, sha256sum.

## Usage examples
```bash
scripts/workable-items/source_hash.sh            # print the digest
scripts/workable-items/source_hash.sh --check    # 0 OK, 1 STALE, 2 unreadable
```

## Edge cases
A missing or empty `bin/.source.sha256` is exit 2, never OK. Rebuild the tracked binaries reproducibly with `GOEXPERIMENT=nodwarf5 GOPROXY=off go build -trimpath -buildvcs=false -ldflags=-buildid=` and write the digest to `bin/.source.sha256`.

## Internal behaviour
`find -print0 | sort -z | xargs -0 sha256sum | sha256sum`.

## Related scripts
[`workable_items_manual`](../manuals/workable_items_manual.md)
