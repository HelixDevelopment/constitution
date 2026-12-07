# fake_ollama.md — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T21:39:40Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Outputs](#outputs)
- [Edge cases — what a reader gets wrong](#edge-cases-what-a-reader-gets-wrong)
- [Side effects](#side-effects)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/lumen/tests/fake_ollama.py` (a TEST fixture server — never a production dependency).

## Overview

A minimal Ollama stand-in for the Lumen tests. It answers the three endpoints Lumen's embedder needs and nothing
else: `GET /api/tags` (lists one model), `POST /api/embed` (returns constant vectors of a fixed dimension), and
`GET /stats` (request and input counters so a test can prove the embedder was actually called). Any other GET
returns the string `Ollama is running`.

Every vector is the same constant (`0.01` repeated `dims` times), so embedding QUALITY is meaningless by design:
this fixture exists to make the indexer run hermetically, never to judge retrieval quality.

## Prerequisites

- `python3` (stdlib only: `http.server`, `json`, `threading`).
- A free TCP port on `127.0.0.1` and a caller willing to bind it.

## Usage examples

```sh
python3 fake_ollama.py 18080 testmodel 8 &
curl -s http://127.0.0.1:18080/api/tags
# {"models": [{"name": "testmodel", "model": "testmodel"}]}

XDG_DATA_HOME=/tmp/xdg OLLAMA_HOST=http://127.0.0.1:18080 \
  LUMEN_EMBED_MODEL=testmodel LUMEN_EMBED_DIMS=8 LUMEN_EMBED_CTX=512 \
  "$LUMEN_BIN" index /path/to/fixture
curl -s http://127.0.0.1:18080/stats
# {"requests": N, "inputs": M}
```

| Positional | Meaning |
| --- | --- |
| `argv[1]` | the port to listen on (integer) |
| `argv[2]` | the model name advertised by `/api/tags` and echoed in embed responses |
| `argv[3]` | the vector dimension `DIMS` |

All three are required: there is no argument parsing, no defaulting and no `--help`. Run with no arguments it
raises `IndexError` and exits non-zero before binding anything.

## Outputs

HTTP responses only; nothing is written to disk. Request logging is suppressed (`log_message` is a no-op), so
the server is silent on stdout/stderr.

## Edge cases — what a reader gets wrong

- **It binds `127.0.0.1` only** — a test that points `OLLAMA_HOST` at a container hostname or the machine's LAN
  address will not reach it.
- **`/api/embed` accepts both a string and a list for `input`** and always answers `len(input)` identical vectors,
  so a client bug that sends one string where a list was meant still produces a plausible-looking response.
- **It is a `ThreadingHTTPServer` and runs until killed**; the test that uses it must kill the PID (the Lumen
  test does exactly that in its trap).
- **`/stats` is the only way to prove the embedder ran.** A test asserting "the index worked" without checking
  `requests > 0` cannot distinguish a real embedding call from a cached index.
- **Any unknown GET returns 200 `Ollama is running`**, so a probe for a nonexistent endpoint looks healthy.
- **The vectors are constant**, so similarity search against this server ranks by insertion order, not by content
  — never draw a recall conclusion from a run against it.

## Side effects

Binds one loopback port for the lifetime of the process. No files, no network egress.

## Internal behaviour

Reads its three positionals at import time, precomputes one vector string, and serves two counters under a lock.
`do_POST` parses the JSON body, counts `requests` and `inputs`, and returns `{"model":…, "embeddings":[ … ]}`.

## Related scripts

| File | Relation |
| --- | --- |
| [test_gen_lumenignore](test_gen_lumenignore.md) | Starts this server, indexes a fixture repo through the real Lumen walker, then kills it |
| [test_lumen_verify](test_lumen_verify.md) | Does NOT need it — that suite uses a stub `lumen` binary instead |
| [gen_lumenignore](gen_lumenignore.md) | The generator whose output the indexer test validates |
| [lumen_verify](lumen_verify.md) | The golden-query verifier for a REAL index |

## Last verified

2026-12-04 (source read in full; exercised indirectly — `test_gen_lumenignore.sh` started it, indexed a fixture
through it and passed, see that guide). Standing alone it was NOT run: the no-argument path raises `IndexError`
by design (measured, exit non-zero).
