#!/usr/bin/env bash
# plugins/pi-constitution/detect_mutation_shard_6.sh - full-suite unit: shard 6 of 8 of
# plugins/pi-constitution/detect_mutation.test.mjs (see the --shard note in that file).
# The mutants are split over eight units so that each stays under the 900 s per-unit limit of the suite runner;
# shard 1 runs the control and the scrub section, shards 2 to 8 the mutants. All eight wrappers are manifest entries.
set -uo pipefail
exec "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/detect_mutation.test.mjs" --shard 6/8
