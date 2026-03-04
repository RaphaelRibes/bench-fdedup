#!/bin/bash
# scripts/wrap_fastuniq.sh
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
TMP_LIST=$(mktemp)
TMP_OUT=$(mktemp)

if [ -z "$INPUT2" ]; then
    # Fastuniq nécessite une liste de fichiers d'input (-i)
    # On met le fichier 2 fois pour simuler une paire (R1=R2) si SE
    echo "$INPUT1" > $TMP_LIST
    echo "$INPUT1" >> $TMP_LIST
else
    echo "$INPUT1" > $TMP_LIST
    echo "$INPUT2" >> $TMP_LIST
fi

# Construction commande de base
# -t q : output FASTQ
# -c 0 : descriptions brutes
BASE_CMD="fastuniq -i $TMP_LIST -t q -c 0 -o $TMP_OUT.1 -p $TMP_OUT.2"

# Gestion Compression Input (Fastuniq ne lit pas gz)
if [[ "$INPUT1" == *.gz ]]; then
    # On va décompresser dans un fichier temporeire nommé que fastuniq lira.
    TMP_DECOMP1=$(mktemp --suffix=.fastq)
    zcat "$INPUT1" > "$TMP_DECOMP1"
    
    if [ -n "$INPUT2" ]; then
        TMP_DECOMP2=$(mktemp --suffix=.fastq)
        zcat "$INPUT2" > "$TMP_DECOMP2"
        echo "$TMP_DECOMP1" > $TMP_LIST
        echo "$TMP_DECOMP2" >> $TMP_LIST
    else
        echo "$TMP_DECOMP1" > $TMP_LIST
        echo "$TMP_DECOMP1" >> $TMP_LIST
    fi
fi

# Gestion Compression Output (Fastuniq écrit brut)
EXEC_CMD="$BASE_CMD"

# Exécution
/usr/bin/time -v -o "${LOG_FILE}.time" \
    bash -c "$EXEC_CMD" 2>> "$LOG_FILE" || STATUS="FAILED"

# Post-traitement Output
if [ "$STATUS" == "SUCCESS" ]; then
    if [[ "$OUTPUT1" == *.gz ]]; then
        pigz -c "$TMP_OUT.1" > "$OUTPUT1"
        if [ -n "$OUTPUT2" ]; then
            pigz -c "$TMP_OUT.2" > "$OUTPUT2"
        fi
    else
        cp "$TMP_OUT.1" "$OUTPUT1"
        if [ -n "$OUTPUT2" ]; then
            cp "$TMP_OUT.2" "$OUTPUT2"
        fi
    fi
fi

# Nettoyage
rm -f $TMP_LIST $TMP_OUT.1 $TMP_OUT.2
if [[ "$INPUT1" == *.gz ]]; then 
    rm -f "$TMP_DECOMP1"
    if [ -n "$INPUT2" ]; then rm -f "$TMP_DECOMP2"; fi
fi

write_metrics "${LOG_FILE}.time" "$METRIC_FILE" "fastuniq" "$SIZE_GB" "$SCENARIO" "$STATUS"