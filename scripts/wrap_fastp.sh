#!/bin/bash
# scripts/wrap_fastp.sh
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
CMD_ARGS="-i $INPUT1 -D" # -D active dedup
if [ -n "$INPUT2" ]; then
    CMD_ARGS="$CMD_ARGS -I $INPUT2"
fi

# Gestion Sortie Décompressée
# Fastp gzip toujours si -o est un fichier. On utilise stdout si l'output ne finit pas par .gz
if [[ "$OUTPUT1" != *.gz ]]; then
    if [ -n "$OUTPUT2" ]; then
        # On ne peut pas utiliser stdout pour PE car ca interleave. Fastp créera des fichiers gz si on ne fait pas gaffe.
        # Mais fastp produit peut-être du plain text si .fastq ? On va forcer fastp à écrire vers des .gz temporaires puis les décompresser.
        TMP_OUT1="${OUTPUT1}.gz"
        TMP_OUT2="${OUTPUT2}.gz"
        CMD_ARGS="$CMD_ARGS -o $TMP_OUT1 -O $TMP_OUT2"
        /usr/bin/time -v -o "${LOG_FILE}.time" fastp $CMD_ARGS 2>> "$LOG_FILE" || STATUS="FAILED"
        if [ "$STATUS" == "SUCCESS" ]; then
            pigz -dc "$TMP_OUT1" > "$OUTPUT1" && rm "$TMP_OUT1"
            pigz -dc "$TMP_OUT2" > "$OUTPUT2" && rm "$TMP_OUT2"
        fi
    else
        CMD_ARGS="$CMD_ARGS -o /dev/stdout"
        /usr/bin/time -v -o "${LOG_FILE}.time" \
            fastp $CMD_ARGS > "$OUTPUT1" 2>> "$LOG_FILE" || STATUS="FAILED"
    fi
else
    CMD_ARGS="$CMD_ARGS -o $OUTPUT1"
    if [ -n "$OUTPUT2" ]; then
        CMD_ARGS="$CMD_ARGS -O $OUTPUT2"
    fi
    /usr/bin/time -v -o "${LOG_FILE}.time" \
        fastp $CMD_ARGS 2>> "$LOG_FILE" || STATUS="FAILED"
fi

write_metrics "${LOG_FILE}.time" "$METRIC_FILE" "fastp" "$SIZE_GB" "$SCENARIO" "$STATUS"