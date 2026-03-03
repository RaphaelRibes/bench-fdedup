# scripts/generate_summary.py

from datetime import datetime

with open(snakemake.output[0], 'w') as f:
    f.write("=== BENCHMARK PCR DEDUPLICATION ===\n")
    f.write(f"Date: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}\n\n")

    tools = [t['name'] for t in snakemake.config['tools']]
    f.write(f"Tools tested: {', '.join(tools)}\n")

    sizes = snakemake.config['sizes_gb']
    f.write(f"Sizes (GB): {', '.join(map(str, sizes))}\n")

    f.write(f"Max RAM: {snakemake.config['resources']['max_ram_gb']}GB\n\n")

    f.write("Scenarios:\n")
    for s in snakemake.config['scenarios']:
        f.write(f"  - {s['id']}: {s['description']}\n")

    f.write("\nResults location: results/metrics/consolidated_benchmark.csv\n")
    f.write("Plots location: results/plots/\n")

print(f"Summary generated: {snakemake.output[0]}")