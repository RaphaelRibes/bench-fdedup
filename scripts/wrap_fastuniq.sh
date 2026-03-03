#!/bin/bash
# scripts/wrap_fastuniq.sh
set -e

source "$(dirname "$0")/lib_metrics.sh"

INPUT=$1
OUTPUT=$2
METRIC_FILE=$3
LOG_FILE=$4
SIZE_GB=$5
SCENARIO=$6

STATUS="SUCCESS"
TMP_LIST=$(mktemp)
TMP_OUT=$(mktemp)

# Fastuniq nécessite une liste de fichiers d'input (-i)
# On met le fichier 2 fois pour simuler une paire (R1=R2) si SE
echo "$INPUT" > $TMP_LIST
echo "$INPUT" >> $TMP_LIST

# Construction commande de base
# -t q : output FASTQ
# -c 0 : descriptions brutes
BASE_CMD="fastuniq -i $TMP_LIST -t q -c 0 -o $TMP_OUT.1 -p $TMP_OUT.2"

# Gestion Compression Input (Fastuniq ne lit pas gz)
if [[ "$INPUT" == *.gz ]]; then
    # On ne peut pas passer le gz directement à fastuniq via -i list facilement sans décompression préalable
    # Pour éviter d'écrire un fichier intermédiaire décompressé (gain de temps IO mais perte espace),
    # on utilise process substitution si possible, mais fastuniq -i attend un fichier liste de fichiers réels.
    # Solution robuste : Décompression temporaire ou pipe nommé.
    # Pour simplifier le benchmark et ne pas fausser avec I/O disque, on accepte que le temps inclue la décompression.
    # On va décompresser dans un fichier temporeire nommé que fastuniq lira.
    TMP_DECOMP=$(mktemp --suffix=.fastq)
    zcat "$INPUT" > "$TMP_DECOMP"

    # Mise à jour liste
    echo "$TMP_DECOMP" > $TMP_LIST
    echo "$TMP_DECOMP" >> $TMP_LIST
fi

# Gestion Compression Output (Fastuniq écrit brut)
if [[ "$OUTPUT" == *.gz ]]; then
    # Fastuniq écrit 2 fichiers pour PE. On va les concaténer ou prendre le premier pour SE benchmark
    # Pour ce benchmark, on considère la sortie R1 comme résultat principal
    EXEC_CMD="$BASE_CMD"
else
    EXEC_CMD="$BASE_CMD"
fi

# Exécution
/usr/bin/time -v -o "${LOG_FILE}.time" \
    bash -c "$EXEC_CMD" 2>> "$LOG_FILE" || STATUS="FAILED"

# Post-traitement Output
if [ "$STATUS" == "SUCCESS" ]; then
    if [[ "$OUTPUT" == *.gz ]]; then
        # Fastuniq sort 2 fichiers (.1 et .2). On prend le premier pour simplifier le benchmark SE
        pigz -c "$TMP_OUT.1" > "$OUTPUT"
    else
        cp "$TMP_OUT.1" "$OUTPUT"
    fi
fi

# Nettoyage
rm -f $TMP_LIST $TMP_OUT.1 $TMP_OUT.2
if [[ "$INPUT" == *.gz ]]; then rm -f "$TMP_DECOMP"; fi

write_metrics "${LOG_FILE}.time" "$METRIC_FILE" "fastuniq" "$SIZE_GB" "$SCENARIO" "$STATUS"