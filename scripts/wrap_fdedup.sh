#!/bin/bash
# scripts/wrap_fdedup.sh
set -e

source "$(dirname "$0")/lib_metrics.sh"

INPUT=$1
OUTPUT=$2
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
/usr/bin/time -v -o "${LOG_FILE}.time" \
    "$FDEDUP_BIN" \
    -f \
    -H 64 \
    "$INPUT" "$OUTPUT" 2>> "$LOG_FILE" || STATUS="FAILED"

write_metrics "${LOG_FILE}.time" "$METRIC_FILE" "fdedup" "$SIZE_GB" "$SCENARIO" "$STATUS"