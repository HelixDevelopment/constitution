# tests/review/test_next_action_mutation.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T22:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)

## Overview
Paired mutations: 48 mutants (review rounds added claim-file, surrogate, print/write-failure and `python3 -OO` mutants; round 5 adopted the eight reviewer mutants RM1..RM8 and added ten for the R4-1/2/3/11/12 fixes) of `next_action.py` are applied to a scratch copy; each must make the test fail; the unmutated copy must pass.

## Usage
`bash tests/review/test_next_action_mutation.sh`. Exit 0 only when the control passes and every mutant is killed.
