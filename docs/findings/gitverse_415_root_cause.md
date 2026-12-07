# GitVerse HTTP 415 — root cause, measured 13 ways

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T22:46:00Z |
| Status | active |

## Table of contents

- [The finding](#the-finding)
- [Method](#method)
- [Request matrix](#request-matrix)
- [How exact the accepted token must be](#how-exact-the-accepted-token-must-be)
- [What the server says it accepts](#what-the-server-says-it-accepts)
- [Second, independent defect: a trailing newline changes the answer](#second-independent-defect-a-trailing-newline-changes-the-answer)
- [Why it blocked release uploads](#why-it-blocked-release-uploads)
- [The prior artefact was itself broken (why this was re-probed)](#the-prior-artefact-was-itself-broken-why-this-was-re-probed)
- [Honest boundary (§11.4.6)](#honest-boundary-1146)
- [Evidence](#evidence)

## The finding

`api.gitverse.ru` enforces **content negotiation on the request `Accept` header**, not on the
request body's media type. It admits exactly one family of values:

```
Accept: application/vnd.gitverse.object+json;version=1
```

Anything else — no `Accept`, `Accept: application/json`, the vendor type **without** `;version=1`,
or `;version=2` — is answered `415 UNSUPPORTED_MEDIA_TYPE`.

The trap that turns a header problem into a blocked release is a **semantic mismatch**: `415` is
defined for an unsupported **request body** media type, so the instinctive remedy is to change
`Content-Type`. Measured here, `Content-Type` **cannot** cause the 415:

| changed header | effect on 415 |
| --- | --- |
| `Accept` (absent / generic / versionless / v2) | **415 — the sole discriminator** |
| `Content-Type` (absent, or `text/plain`) | never 415 — a *different* 422 instead |

`415` is returned even for a **bodiless `GET`** (attempt A2). A response about a request that has
no body cannot be about that body's media type. That single fact is the whole diagnosis, and it is
what a caller reads past when it "fixes" `Content-Type` and watches the 415 persist — which is
exactly the history recorded in `scripts/release/release_all.sh:1136-1145` ("reading that as a
network block was a misdiagnosis"). That comment also records `400 VALIDATION_ERROR` on some
paths; this matrix saw `415` on every `Accept` failure and did not reproduce a `400`.

## Method

- Base URL `https://api.gitverse.ru` (no `/api/v1` prefix).
- Read-only: `GET /repos/helixdevelopment/HelixConstitution`, and
  `POST /repos/helixdevelopment/HelixConstitution/releases` with a body that **omits `tag_name`**,
  which GitVerse always rejects with `422`. **No release can be created by this probe.** Every
  POST was inspected for `422`/`415`/`500`, never `200`/`201`.
- Credential read **by name only** in a subshell (`GITVERSE_TOKEN`, from `$HOME/api_keys.sh`);
  every captured body was `sed`-masked before being written, and a control-needled leak check
  (positive control on the key file = 1 hit, evidence tree = 0 hits, instrument proven able to see
  the needle) reports `NO-LEAK`.
- `curl` invoked with an explicit `-X <METHOD>`; headers captured with `-D`, bodies with `-o`,
  `curl` stderr captured per attempt to its own file. No `2>/dev/null`.
- Every attempt reached the server (13/13 valid responses). Reproduce with
  `evidence/gitverse_415_2026-12-06/probe.sh` and `probe2.sh`.

## Request matrix

`A` = `Authorization: Bearer <token>`; `ACC` = `application/vnd.gitverse.object+json;version=1`;
`VND` = `application/vnd.gitverse.object+json` (versionless).

| # | method + endpoint | request headers (beyond `A`) | status | response excerpt |
| --- | --- | --- | --- | --- |
| A1 | GET `/repos/{o}/{r}` | `Accept: ACC` | **200** | repo object (`id:258154`, …) |
| A2 | GET `/repos/{o}/{r}` | *(no Accept)* | **415** | `{"error":{"code":"UNSUPPORTED_MEDIA_TYPE","message":"Unsupported Media Type",…,"status":415}}` |
| A3 | GET `/repos/{o}/{r}` | `Accept: application/json` | **415** | same `UNSUPPORTED_MEDIA_TYPE` |
| A4 | GET `/repos/{o}/{r}` | `Accept: VND` *(no version)* | **415** | same `UNSUPPORTED_MEDIA_TYPE` |
| B1 | POST `/releases` | `Accept: ACC`, `Content-Type: application/json`, body `{}` | **422** | `{"error":{"code":"UNPROCESSABLE_ENTITY","message":"TagName: Required; Title: Required",…}}` |
| B2 | POST `/releases` | identical to B1 **except body `{}\n`** | **422** | `{"error":{"code":"VALIDATION_ERROR","message":"Request body must not be empty",…}}` |
| B3 | POST `/releases` | `Accept: ACC`, **no Content-Type**, body `{}` | **422** | `TagName: Required; Title: Required` — **accepted** |
| B4 | POST `/releases` | `Accept: ACC`, `Content-Type: text/plain`, body `{}` | **422** | `{"error":{"code":"UNPROCESSABLE_ENTITY","message":"Unsupported Content-Type",…}}` — a *different* 422, **not 415** |
| B5 | POST `/releases` | `Content-Type: application/json`, **no Accept** | **415** | `UNSUPPORTED_MEDIA_TYPE` |
| B6 | POST `/releases` | `Accept: VND` (versionless), `Content-Type: application/json` | **415** | `UNSUPPORTED_MEDIA_TYPE` |
| B7 | POST `/releases` | `Accept: application/json`, `Content-Type: application/json` | **415** | `UNSUPPORTED_MEDIA_TYPE` |
| B8 | POST `/releases` | `Accept: ACC`, `Content-Type: multipart/form-data` | **500** | `text/plain` → `Internal Server Error` |
| C1 | GET `/repos/{o}/{r}` | `Accept: application/vnd.github+json` | **415** | `UNSUPPORTED_MEDIA_TYPE` |

Established: **B3 and B1 prove the release endpoint is not 415-blocked when `Accept` is correct** —
the request gets past negotiation into payload validation (`422`, a normal application-level
answer). `Content-Type` is irrelevant to the 415 (B3 has none, B4 has a wrong one, neither is 415).

## How exact the accepted token must be

Six further `GET`s, same endpoint, varying only `Accept`:

| `Accept` value | status |
| --- | --- |
| `application/vnd.gitverse.object+json; version=1` (space after `;`) | **200** |
| `application/vnd.gitverse.object+json;version=1` (exact) | **200** |
| `application/vnd.gitverse.object+json;version=1 ` (trailing space) | **200** |
| `application/json, application/vnd.gitverse.object+json;version=1` (list, generic first) | **200** |
| `application/vnd.gitverse.object+JSON;version=1` (**uppercase subtype**) | **415** |
| `application/vnd.gitverse.object+json;version=2` | **415** |

So the match is a proper media-type **list** negotiation (a list query is honoured), parameter
whitespace is tolerated — but the **subtype is compared case-sensitively**. That deviates from
RFC 9110 §8.3.1, which makes the type/subtype token case-insensitive; it is a server-side property
that makes a "cosmetically fixed" header still fail.

## What the server says it accepts

Nothing machine-readable. The full `415` response headers are:

```
HTTP/2 415
content-type: application/json;charset=utf-8
content-length: 160
cache-control: max-age=0, private, must-revalidate, no-transform
gitverse-api-latest-version: 1
vary: Origin
x-content-type-options: nosniff
x-frame-options: SAMEORIGIN
server: SOWA
```

There is **no `Accept` response header, no `Allow`, no `WWW-Authenticate`** advertising the
supported media type, and **no `vary: Accept`** — not even on the `200` (which carries
`vary: Origin` only). The accepted type is discoverable only from the `documentation_url`
(`https://gitverse.ru/docs/developers/public-api`) carried in the error body, or by probing. A
shared cache in front of this origin would also have no instruction that the response varies by
`Accept`.

## Second, independent defect: a trailing newline changes the answer

B1 vs B2 differ **only** by a `\n` after the JSON, and return different error codes. Reproduced at
realistic payload size (241 vs 242 bytes) and **deterministically, N=3** — byte-identical response
signatures per arm:

| body | status | code | message |
| --- | --- | --- | --- |
| `{…}` no trailing newline | 422 | `UNPROCESSABLE_ENTITY` | `TagName: Required` |
| `{…}\n` trailing newline | 422 | `VALIDATION_ERROR` | `Request body must not be empty` |

That message is a lie about a 242-byte body, and it collides with logic in this repo:
`scripts/release/release_all.sh:1184` treats `422` + `must not be empty` as **GitVerse's
duplicate-tag signature** and records `SKIP "already exists"`. A payload carrying a trailing
newline would therefore be reported as "release already exists" — a false SKIP, not a failure.

`scripts/forge/providers/gitverse.sh:64` builds its payload with `jq -n … > payload.json`, and
`jq` **does** terminate its output with a newline, so the `forge.sh` release-create path sends the
newline form while `release_all.sh` (a `python3 … json.dumps` heredoc, no newline) does not. The
`forge.sh` path additionally maps `409|422` to `FG_CREATE=exists`, so this body would be reported
as "exists" there too.

## Why it blocked release uploads

Two layers, and only the first is about the server:

1. **Server:** the endpoint requires the versioned vendor media type in `Accept` on *every*
   request and answers `415` otherwise — including on bodiless requests.
2. **Client-side misattribution:** because `415` nominally concerns the request body, the natural
   repair touches `Content-Type`, which cannot affect this decision. The 415 then persists,
   inviting the second wrong conclusion — "the gateway is blocking this host" (the recorded
   history in `release_all.sh`).

All three in-repo GitVerse call sites now send the header, so the release path is **not**
415-blocked today:

- `scripts/forge/providers/gitverse.sh:30` — `FG_HDRS=('Accept: …;version=1')`, applied to every
  request by `scripts/forge/lib/http.sh:89`;
- `scripts/release/release_all.sh:1147-1176` — `publish_gitverse()` sets the versioned `Accept`
  (1151) and sends `Content-Type: application/json` on the POST (1176); its own `415` branch at
  1197 reports a missing header;
- `scripts/security/forge_branch_protect.sh:264` and
  `scripts/issue_sync/adapters/gitverse.py:47`.

Residual drift found while checking compliance: the `issue_sync` adapter's **docstring**
(`gitverse.py:2`) states the header as `Accept: application/vnd.gitverse.object+json` — the
versionless form, which this matrix shows returns `415`. Its actual `default_headers` carries
`;version=1`, so the code is right and the prose is wrong. Any future caller written from that
docstring would reproduce the original defect.

## The prior artefact was itself broken (why this was re-probed)

`/tmp/gv_probe.sh`, `/tmp/gv_auth.py` and `/tmp/gv_docs.py` named in the task **do not exist**. The
surviving artefact is `/tmp/gv_probe_1259413/p3.sh`, and it cannot produce a 415 verdict:

```
$ cat e.tag_existing
curl: (6) Could not resolve host: GET
```

`run()` shifts the label and passes the method word as a positional argument to `curl` with no
`-X`, so curl treated `GET`/`POST` as a URL. Headers for the real request *were* still captured
(curl processed both URLs), so `h.*` and `e.*` in that directory describe different things, `b.*`
bodies were never written at all, and `summary.txt` holds bare `body:` lines:
`error = broken request`, `headers = a real response from the same second`. It is a mixed-provenance
artefact, and its `h.tag_existing` (a real `200`) would read as a successful probe. This
investigation re-probed from scratch rather than inherit that.

## Honest boundary (§11.4.6)

Measured: the `Accept` discriminator and the trailing-newline discriminator, live, with
deterministic repeats. NOT measured: whether GitVerse intends the case-sensitivity or the
"must not be empty" body as documented behaviour (only the `documentation_url` is cited, and the
public API docs were **not** read for this note); whether `B8`'s `500` is a server bug or a
deliberate rejection; whether the real release payload (`tag_name` present) behaves like `{}` under
the trailing newline — that payload **cannot** be tested without creating a release, so the
"trailing newline ⇒ false 'already exists'" consequence is inferred from the shared `422` handler
path, not observed end-to-end. `PATCH /releases/{id}` was not probed.

The fix suggested by this evidence — build JSON payloads without a trailing newline, and treat
`422 VALIDATION_ERROR / "must not be empty"` as its **own** condition rather than as the
duplicate-tag signature — is a code change in `release_all.sh` / `gitverse.sh` and was **not
made**: this task establishes the root cause only.

## Evidence

`docs/findings/evidence/gitverse_415_2026-12-06/` — `probe.sh`, `probe2.sh` (reproducible,
credential read by name only), `summary.txt` (13 attempts, masked; sha256
`ff23c3b53c07d85a…`), `summary2.txt` (4 trailing-newline attempts, masked; sha256
`38a7792ef5074f4f…`), `headers/*.http` (13 full response header blocks),
`bodies/*.json` (13 response bodies).
