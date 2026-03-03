#!/bin/bash
# scripts/wrap_clumpify.sh
set -e

source "$(dirname "$0")/lib_metrics.sh"

INPUT=$1
OUTPUT=$2
METRIC_FILE=$3
LOG_FILE=$4
SIZE_GB=$5
SCENARIO=$6

STATUS="SUCCESS"

# Clumpify détecte la compression via l'extension .gz ou .bz2
# On force dedupe=t
# groups=auto gère la mémoire, mais on laisse Slurm limiter à 50GB
CMD="clumpify.sh in=$INPUT out=$OUTPUT dedupe=t groups=auto overwrite=t"

# Exécution
/usr/bin/time -v -o "${LOG_FILE}.time" \
    bash -c "$CMD" 2>> "$LOG_FILE" || STATUS="FAILED"

write_metrics "${LOG_FILE}.time" "$METRIC_FILE" "clumpify" "$SIZE_GB" "$SCENARIO" "$STATUS"