#!/bin/bash
# scripts/activate.sh
# Script d'activation de l'environnement Pixi

export BENCH_FDEDUP_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PATH="$BENCH_FDEDUP_ROOT/scripts:$PATH"
export FDDEDUP_BIN="$BENCH_FDEDUP_ROOT/tools/fdedup/target/release/fdedup"

echo "✓ Bench FDedup environment activated"
echo "  Root: $BENCH_FDEDUP_ROOT"
echo "  FDedup: $FDDEDUP_BIN"