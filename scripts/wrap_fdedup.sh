#!/bin/bash
# scripts/wrap_fdedup.sh
set -e

source "$(dirname "$0")/lib_metrics.sh"

IFS=',' read -r -a INPUTS <<< "$1"
IFS=',' read -r -a OUTPUTS <<< "$2"

INPUT1="${INPUTS[0]}"
INPUT2="${INPUTS[1]:-}"
OUTPUT1="${OUTPUTS[0]}"
OUTPUT2="${OUTPUTS[1]:-}"

METRIC_FILE=$3
LOG_FILE=$4
SIZE_GB=$5
SCENARIO=$6

# Chemin vers le binaire compilé (relatif au root du projet)
FDEDUP_BIN="./tools/fdedup/target/release/fdedup"

if [ ! -f "$FDEDUP_BIN" ]; then
    echo "Error: FDedup binary not found. Run 'pixi run build_fdedup' first."
    exit 1
fi

STATUS="SUCCESS"

# Exécution avec mesure de temps

CMD_ARGS="-1 $INPUT1 -o $OUTPUT1"
if [ -n "$INPUT2" ]; then
    CMD_ARGS="$CMD_ARGS -2 $INPUT2 -p $OUTPUT2"
fi

/usr/bin/time -v -o "${LOG_FILE}.time" \
    "$FDEDUP_BIN" \
    -f \
    -H 64 \
    $CMD_ARGS 2>> "$LOG_FILE" || STATUS="FAILED"

write_metrics "${LOG_FILE}.time" "$METRIC_FILE" "fdedup" "$SIZE_GB" "$SCENARIO" "$STATUS"