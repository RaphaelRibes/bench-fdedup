#!/bin/bash
# scripts/wrap_fastp.sh
set -e

source "$(dirname "$0")/lib_metrics.sh"

INPUT=$1
OUTPUT=$2
METRIC_FILE=$3
LOG_FILE=$4
SIZE_GB=$5
SCENARIO=$6

STATUS="SUCCESS"
CMD_ARGS="-i $INPUT -D" # -D active dedup

# Gestion Sortie Décompressée
# Fastp gzip toujours si -o est un fichier. On utilise stdout si l'output ne finit pas par .gz
if [[ "$OUTPUT" != *.gz ]]; then
    CMD_ARGS="$CMD_ARGS -o /dev/stdout"
    # On exécute et on redirige le stdout vers le fichier
    /usr/bin/time -v -o "${LOG_FILE}.time" \
        fastp $CMD_ARGS > "$OUTPUT" 2>> "$LOG_FILE" || STATUS="FAILED"
else
    CMD_ARGS="$CMD_ARGS -o $OUTPUT"
    /usr/bin/time -v -o "${LOG_FILE}.time" \
        fastp $CMD_ARGS 2>> "$LOG_FILE" || STATUS="FAILED"
fi

write_metrics "${LOG_FILE}.time" "$METRIC_FILE" "fastp" "$SIZE_GB" "$SCENARIO" "$STATUS"