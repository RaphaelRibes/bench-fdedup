#!/bin/bash
set -e

echo "=== Building FDedup ==="

# Cloner si le dossier n'existe pas
if [ ! -d "tools/fdedup" ]; then
    echo "Cloning repository..."
    git clone https://gitlab.etu.umontpellier.fr/rapha-l-ribes-m2-internship/fdedup.git tools/fdedup
fi

# Compilation
echo "Compiling with Cargo..."
cd tools/fdedup
cargo build --release

echo "FDedup built successfully at tools/fdedup/target/release/fdedup"
