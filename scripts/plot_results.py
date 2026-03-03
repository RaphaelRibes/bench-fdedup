# scripts/plot_results.py

import polars as pl
import matplotlib.pyplot as plt
import seaborn as sns
import sys


def main():
    scenario = snakemake.params.scenario

    # Charger les données
    df = pl.read_csv(snakemake.input[0])

    # Filtrer par scénario
    df_scenario = df.filter(pl.col("scenario") == scenario)

    # Filtrer les données valides (pas NaN pour RAM)
    df_plot = df_scenario.filter(pl.col("ram_gb").is_not_null())

    if len(df_plot) == 0:
        print(f"Warning: No valid data for scenario {scenario}", file=sys.stderr)
        # Créer un plot vide
        fig, ax = plt.subplots(figsize=(12, 6))
        ax.text(0.5, 0.5, "No valid data", ha='center', va='center', transform=ax.transAxes)
        plt.savefig(snakemake.output[0], dpi=150, bbox_inches='tight')
        return

    # Conversion pandas pour seaborn
    df_pd = df_plot.to_pandas()

    # Création des plots
    fig, axes = plt.subplots(1, 2, figsize=(16, 6))

    # Plot 1: RAM vs Taille
    ax1 = axes[0]
    sns.lineplot(data=df_pd, x='size_gb', y='ram_gb', hue='tool', marker='o', ax=ax1)
    ax1.set_xlabel('Taille Input (GB)')
    ax1.set_ylabel('Mémoire Max Utilisée (GB)')
    ax1.set_title(f'Consommation Mémoire - {scenario}')
    ax1.axhline(y=50, color='red', linestyle='--', label='Limite 50GB')
    ax1.legend(bbox_to_anchor=(1.05, 1), loc='upper left')
    ax1.grid(True, alpha=0.3)

    # Plot 2: Temps vs Taille
    ax2 = axes[1]
    sns.lineplot(data=df_pd, x='size_gb', y='time_sec', hue='tool', marker='s', ax=ax2)
    ax2.set_xlabel('Taille Input (GB)')
    ax2.set_ylabel('Temps d\'exécution (secondes)')
    ax2.set_title(f'Temps d\'Exécution - {scenario}')
    ax2.legend(bbox_to_anchor=(1.05, 1), loc='upper left')
    ax2.grid(True, alpha=0.3)

    plt.tight_layout()
    plt.savefig(snakemake.output[0], dpi=150, bbox_inches='tight')
    plt.close()

    print(f"Plot saved: {snakemake.output[0]}")


if __name__ == "__main__":
    main()