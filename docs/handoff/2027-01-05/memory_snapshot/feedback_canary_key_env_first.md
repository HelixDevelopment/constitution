# Memory snapshot: feedback_canary_key_env_first

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: canary-key-env-first
description: Key-leak experiments must run with ambient provider keys unset; Jev key lookup reads the environment before the keys file
metadata:
  node_type: memory
  type: feedback
  originSessionId: 91fd967e-9190-4af9-91e0-3c9a5a91e336
  modified: 2026-12-03T14:56:51.633Z
```

Run every Jev key-leak or canary experiment with `env -u OPENROUTER_API_KEY -u TYPESAFE_API_KEY -u LLMCTL_API_KEY`, and print only hit counts, never a listener's raw headers.

**Why:** `_jev_key_value` (scripts/jev/lib_keys.sh) reads the environment before the keys file, and agent sessions on this host export the real keys. On 2026-12-03 (W16 review) a canary planted in a redirected `api_keys.sh` was ignored, the real OpenRouter key was sent to a local test listener, and its value was printed into the transcript; rotation was recommended.

**How to apply:** any reviewer or test that redirects HOME or `JEV_API_KEYS_FILE` to plant a canary also unsets the ambient key variables, and masks or counts instead of echoing captured requests. Related: [[use-lumen-codegraph-always]]
