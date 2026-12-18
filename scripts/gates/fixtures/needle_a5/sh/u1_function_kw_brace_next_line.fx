#!/bin/bash
cbg_init() { :; }
function cbg_validate_waiver
{
    echo "refused: control_needle_ABSENT" >&2
    echo "refused: mechanism_NEVER_OBSERVED_REFUSING" >&2
    return 1
}
