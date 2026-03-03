#!/bin/bash
set -e

echo "=== Building FDedup ==="

# 1. Nettoyage environnemental pour éviter les conflits de linker
# On désactive temporairement les variables d'environnement de Conda qui forcent l'usage de son propre compiler
export CC=$(which gcc)
export CXX=$(which g++)
unset CONDA_BUILD_CROSS_COMPILATION
unset HOST_CC
unset HOST_CXX

echo "Using system compiler: $CC"
echo "Using system C++ compiler: $CXX"

# 2. Cloner si le dossier n'existe pas
if [ ! -d "tools/fdedup" ]; then
    echo "Cloning repository..."
    git clone https://gitlab.etu.umontpellier.fr/rapha-l-ribes-m2-internship/fdedup.git tools/fdedup
fi

# 3. Compilation
echo "Compiling with Cargo (using system linker)..."
cd tools/fdedup

# On lance cargo en s'assurant qu'il utilise le bon linker
# L'astuce est de définir RUSTFLAGS pour dire à rustc d'utiliser le linker système explicitement si nécessaire,
# mais souvent, exporter CC/CXX suffit car cargo les détecte.
cargo build --release

# Vérification
if [ -f "target/release/fdedup" ]; then
    echo "✅ FDedup built successfully at tools/fdedup/target/release/fdedup"
    # Test rapide
    ./target/release/fdedup --version
else
    echo "❌ Erreur : Le binaire n'a pas été généré."
    exit 1
fi