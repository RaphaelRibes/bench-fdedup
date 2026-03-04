#!/bin/bash
# scripts/wrap_clumpify.sh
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

STATUS="SUCCESS"

# Clumpify détecte la compression via l'extension .gz ou .bz2
# On force dedupe=t
# groups=auto gère la mémoire, mais on laisse Slurm limiter à 50GB
if [ -n "$INPUT2" ]; then
    CMD="clumpify.sh in=$INPUT1 in2=$INPUT2 out=$OUTPUT1 out2=$OUTPUT2 dedupe=t groups=auto overwrite=t"
else
    CMD="clumpify.sh in=$INPUT1 out=$OUTPUT1 dedupe=t groups=auto overwrite=t"
fi

# Exécution
/usr/bin/time -v -o "${LOG_FILE}.time" \
    bash -c "$CMD" 2>> "$LOG_FILE" || STATUS="FAILED"

write_metrics "${LOG_FILE}.time" "$METRIC_FILE" "clumpify" "$SIZE_GB" "$SCENARIO" "$STATUS"