# scripts/aggregate_results.py

import polars as pl
from pathlib import Path
import sys


def main():
    # Récupérer tous les fichiers CSV d'input
    input_files = snakemake.input
    if isinstance(input_files, str):
        input_files = [input_files]

    dfs = []

    for csv_file in input_files:
        try:
            df = pl.read_csv(csv_file)
            dfs.append(df)
        except Exception as e:
            print(f"Warning: Could not read {csv_file}: {e}", file=sys.stderr)

    if not dfs:
        print("Error: No valid CSV files found", file=sys.stderr)
        sys.exit(1)

    # Concaténation
    consolidated = pl.concat(dfs)

    # Nettoyage des données
    consolidated = consolidated.with_columns([
        pl.col("ram_gb").str.replace("NaN", None).cast(pl.Float64, strict=False),
        pl.col("time_sec").str.replace(":", ".").cast(pl.Float64, strict=False)
    ])

    # Ajouter métadonnées
    consolidated = consolidated.with_columns([
        pl.lit("benchmark_v1").alias("version"),
        pl.lit("50GB").alias("ram_limit")
    ])

    # Sauvegarde
    consolidated.write_csv(snakemake.output[0])

    print(f"Consolidated {len(dfs)} files into {snakemake.output[0]}")
    print(f"Total rows: {len(consolidated)}")


if __name__ == "__main__":
    main()