#!/bin/bash
# scripts/activate_slurm.sh
# Script d'activation spécifique Slurm

if command -v squeue &> /dev/null; then
    echo "✓ Slurm client available"
else
    echo "⚠ Warning: Slurm client not found in PATH"
fi

export SNAKEMAKE_PROFILE="$BENCH_FDEDUP_ROOT/profiles/slurm"