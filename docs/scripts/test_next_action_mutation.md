# tests/review/test_next_action_mutation.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T14:37:49Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)

## Overview
Paired mutations: 10 mutants of `next_action.py` are applied to a scratch copy; each must make the test fail; the unmutated copy must pass.

## Usage
`bash tests/review/test_next_action_mutation.sh`. Exit 0 only when the control passes and every mutant is killed.
