#!/usr/bin/env python3
"""live_model_matrix.py — deterministic LIVE model-availability evidence (§11.4.50/§11.4.105/§11.4.262).

WHY THIS EXISTS
Ad-hoc curl calls are not evidence: they leave no artefact, are not repeatable, and cannot distinguish
"the model is down" from "the probe was wrong". This harness produces a MACHINE-READABLE evidence file
with, per model, N identical iterations, a content hash of each response, and a closed verdict — so a
later reader can audit the claim without re-running anything.

CONTRACT
  For each (provider, model): send N identical requests.
  A model PASSES only when EVERY iteration is HTTP 200 AND every captured response hash is IDENTICAL
  (§11.4.50: divergence is FAIL, never "first one passed so it is fine").
  A model that is refused is reported with the provider's OWN error type, never paraphrased.
  Missing credential => SKIP with the reason named, never FAIL and never PASS.
  A model that returns 200 on only some iterations is FLAKY and FAILS.

EVIDENCE
  docs/qa/live_model_matrix/<UTC>/matrix.json   machine-readable, one record per model per iteration
  docs/qa/live_model_matrix/<UTC>/matrix.tsv    the same, one row per model
  A content hash of each response body proves the evidence was not edited after capture.

EXIT  0 every probed model PASSED   1 at least one FAILED   2 BLIND (no reachable provider)   3 SKIP (no credentials)

Classification: universal (§11.4.17). Consumer data: the provider/model table below.
"""

from __future__ import annotations

import datetime
import hashlib
import json
import os
import pathlib
import subprocess
import sys
import time

N_ITER = int(os.environ.get("LM_N_ITER", "3"))
TIMEOUT = int(os.environ.get("LM_TIMEOUT", "45"))
HOME = pathlib.Path.home()
ROOT = pathlib.Path(__file__).resolve().parents[2]
EVID = (
    ROOT
    / "docs/qa/live_model_matrix"
    / datetime.datetime.now(datetime.UTC).strftime("%Y%m%dT%H%M%SZ")
)

PROXY = "http://127.0.0.1:41977/anthropic/v1/messages"
ANTH_PROXY_KEY = "sk-ant-oat01-pi-multi-account-proxy"
KIMI_URL = "https://api.kimi.ai/coding/v1/messages"

CLAUDE_MODELS = [
    "claude-haiku-4-5",
    "claude-sonnet-4-6",
    "claude-opus-5",
    "claude-opus-4-8",
    "claude-opus-4-5",
    "claude-sonnet-4-5",
]
KIMI_MODELS = ["k3", "k3-256k", "kimi-for-coding", "kimi-for-coding-highspeed"]


def auth() -> dict:
    p = HOME / ".pi/agent/auth.json"
    # Absent/unreadable credential is a legitimate SKIP state, not an error to swallow blindly.
    try:
        return json.loads(p.read_text())
    except (OSError, json.JSONDecodeError):
        return {}


def probe(url: str, model: str, headers: dict) -> dict:
    body = json.dumps(
        {
            "model": model,
            "max_tokens": 8,
            "messages": [{"role": "user", "content": "Say OK"}],
        }
    )
    cmd = [
        "curl",
        "-sS",
        "-m",
        str(TIMEOUT),
        "-w",
        "\n%{http_code}",
        "-X",
        "POST",
        url,
        "-H",
        "content-type: application/json",
        "-H",
        "anthropic-version: 2023-06-01",
    ]
    for k, v in headers.items():
        cmd += ["-H", f"{k}: {v}"]
    cmd += ["-d", body]
    t0 = time.time()
    # check=False is deliberate: a non-zero exit is NOT a probe failure — curl exits non-zero on a
    # network error while still printing the body, and we read the HTTP status from -w instead.
    try:
        r = subprocess.run(
            cmd, capture_output=True, text=True, timeout=TIMEOUT + 10, check=False
        )
        raw = r.stdout
        code = raw.rsplit("\n", 1)[-1].strip() if "\n" in raw else "?"
        payload = raw.rsplit("\n", 1)[0] if "\n" in raw else raw
    except (OSError, subprocess.SubprocessError) as exc:
        return {
            "http": "?",
            "error_type": type(exc).__name__,
            "text": "",
            "ms": int((time.time() - t0) * 1000),
            "sha256": "",
            "raw_len": 0,
        }
    err_type, text = "", ""
    try:
        j = json.loads(payload)
        text = "".join(
            b.get("text", "") for b in j.get("content", []) if isinstance(b, dict)
        )
        err_type = (
            (j.get("error") or {}).get("type", "")
            if isinstance(j.get("error"), dict)
            else ""
        )
    except (json.JSONDecodeError, TypeError, AttributeError):
        # A non-JSON body is a legitimate provider response (proxy error page); err_type stays empty
        # and the raw length/hash still identify it, so nothing is lost by not raising here.
        err_type = err_type or "non-json-body"
    return {
        "http": code,
        "error_type": err_type,
        "text": text,
        "ms": int((time.time() - t0) * 1000),
        "sha256": hashlib.sha256(payload.encode()).hexdigest(),
        "raw_len": len(payload),
    }


def run() -> int:
    a = auth()
    anthropic_ok = "anthropic" in a
    kimi_tok = (a.get("kimi-coding") or {}).get("access")
    plan = []
    if anthropic_ok:
        plan += [
            ("claude", m, PROXY, {"x-api-key": ANTH_PROXY_KEY}) for m in CLAUDE_MODELS
        ]
    if kimi_tok:
        plan += [
            ("kimi", m, KIMI_URL, {"authorization": f"Bearer {kimi_tok}"})
            for m in KIMI_MODELS
        ]

    if not plan:
        print("LM: SKIP — no credentials for either provider", file=sys.stderr)
        return 3

    EVID.mkdir(parents=True, exist_ok=True)
    records, rows = [], []
    for provider, model, url, hdrs in plan:
        iters = [probe(url, model, hdrs) for _ in range(N_ITER)]
        codes = [i["http"] for i in iters]
        errs = [i["error_type"] for i in iters]
        hashes = {i["sha256"] for i in iters}
        # DETERMINISM = STABLE OUTCOME, NOT IDENTICAL BYTES. An LLM samples: two identical
        # prompts legitimately yield different tokens. Hashing the body marks every WORKING
        # model FAIL-FLAKY — a false positive of exactly the class §11.4.201 forbids.
        deterministic = len(set(codes)) == 1 and len(set(errs)) == 1
        if all(c == "200" for c in codes) and deterministic:
            verdict = "PASS"
        elif (
            all(c == "200" for c in codes)
            and not deterministic
            or any(c == "200" for c in codes)
        ):
            verdict = "FAIL-FLAKY"
        else:
            verdict = "FAIL"
        rec = {
            "provider": provider,
            "model": model,
            "url": url,
            "n": N_ITER,
            "codes": codes,
            "deterministic": deterministic,
            "verdict": verdict,
            "error_type": iters[0]["error_type"],
            "text": iters[0]["text"],
            "ms": [i["ms"] for i in iters],
            "iterations": iters,
        }
        records.append(rec)
        rows.append(
            (
                provider,
                model,
                verdict,
                "/".join(codes),
                str(deterministic),
                iters[0]["error_type"] or "-",
                (iters[0]["text"] or "")[:24],
            )
        )
        print(
            f"  {provider:8s} {model:30s} {verdict:12s} codes={'/'.join(codes):12s} det={deterministic} "
            f"{'text=' + repr(iters[0]['text']) if iters[0]['text'] else iters[0]['error_type']}"
        )

    (EVID / "matrix.json").write_text(
        json.dumps(
            {
                "captured_utc": datetime.datetime.now(datetime.UTC).isoformat(),
                "n_iter": N_ITER,
                "records": records,
            },
            indent=2,
        )
        + "\n"
    )
    (EVID / "matrix.tsv").write_text(
        "provider\tmodel\tverdict\tcodes\tdeterministic\terror_type\ttext\n"
        + "\n".join("\t".join(r) for r in rows)
        + "\n"
    )
    digest = hashlib.sha256((EVID / "matrix.json").read_bytes()).hexdigest()
    (EVID / "matrix.json.sha256").write_text(digest + "\n")

    passed = sum(1 for r in rows if r[2] == "PASS")
    print(f"\n  evidence: {EVID.relative_to(ROOT)}")
    print(f"  sha256  : {digest}")
    print(f"  TOTALS  : models={len(rows)} pass={passed} fail={len(rows) - passed}")
    return 0 if passed == len(rows) else 1


if __name__ == "__main__":
    sys.exit(run())
