#!/bin/bash
set -e

echo "=== Downloading Reference Genome ==="
mkdir -p resources

if [ ! -f "resources/hg38.fa" ]; then
    echo "Downloading HG38..."
    wget -q -O resources/hg38.fa.gz "ftp://ftp.ebi.ac.uk/pub/databases/gencode/Gencode_human/release_44/GRCh38.primary_assembly.genome.fa.gz"
    echo "Decompressing..."
    pigz -d resources/hg38.fa.gz
    echo "Reference genome downloaded."
else
    echo "Reference genome already exists."
fi
