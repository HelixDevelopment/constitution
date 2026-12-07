#!/usr/bin/env bash
exec python3 -I "$(dirname "${BASH_SOURCE[0]}")/test_pi_live_matrix_mutation.py" "$@"
