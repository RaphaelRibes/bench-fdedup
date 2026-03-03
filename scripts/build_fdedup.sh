#!/bin/bash
set -e

echo "=== Building FDedup ==="

# 1. CRITIQUE: Forcer Rust à utiliser le linker système
# Le problème est que rustc (de Conda) utilise son propre linker par défaut
export RUSTFLAGS="-C linker=$(which gcc)"
export CC=$(which gcc)
export CXX=$(which g++)

# 2. Désactiver les variables Conda qui interfèrent
unset CONDA_BUILD_CROSS_COMPILATION
unset HOST_CC
unset HOST_CXX
unset CPPFLAGS
unset LDFLAGS

echo "Using Rust linker: $(which gcc)"
echo "RUSTFLAGS: $RUSTFLAGS"

# 3. Cloner si le dossier n'existe pas
if [ ! -d "tools/fdedup" ]; then
    echo "Cloning repository..."
    git clone https://gitlab.etu.umontpellier.fr/rapha-l-ribes-m2-internship/fdedup.git tools/fdedup
fi

# 4. NETTOYER l'ancienne compilation (important après échec)
echo "Cleaning previous build artifacts..."
cd tools/fdedup
cargo clean

# 5. Compilation avec le bon linker
echo "Compiling with Cargo..."
cargo build --release

# 6. Vérification
if [ -f "target/release/fdedup" ]; then
    echo "✅ FDedup built successfully at tools/fdedup/target/release/fdedup"
    ./target/release/fdedup --version
else
    echo "❌ Error: Binary not generated"
    exit 1
fi