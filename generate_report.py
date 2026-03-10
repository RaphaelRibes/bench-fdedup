import csv
import os

out_rows = []

mreads = snakemake.params.get("mreads", "N/A")
paired = snakemake.params.get("paired", "N/A")
in_out = snakemake.params.get("in_out", "N/A")

runs = int(snakemake.params.get("runs", 1))

config_path = snakemake.params.get("config_path", "")

for tool in snakemake.params.tools:
    for run in range(1, runs + 1):
        status_file = f"results/{config_path}/{tool}/run_{run}/status.txt"
        bench_file = f"benchmarks/{config_path}/{tool}_{run}.tsv"
        
        with open(status_file, "r") as f:
            status = f.read().strip()
        
        row_data = {
            "reads": mreads,
            "mode": paired,
            "in_out": in_out,
            "tool": tool,
        }
        
        try:
            with open(bench_file, "r") as f:
                reader = csv.DictReader(f, delimiter="\t")
                row = next(reader)
                
                if status.startswith("OOM_OR_FAIL"):
                    row["s"] = "OOM"
                    row["max_rss"] = "OOM"
                    row["io_in"] = "OOM"
                    row["io_out"] = "OOM"
                    
                row_data.update({
                    "s": row.get("s", "N/A"),
                    "max_rss": row.get("max_rss", "N/A"),
                    "io_in": row.get("io_in", "N/A"),
                    "io_out": row.get("io_out", "N/A")
                })
                out_rows.append(row_data)
        except Exception as e:
            row_data.update({
                "s": "Failed",
                "max_rss": "Failed",
                "io_in": "Failed",
                "io_out": "Failed"
            })
            out_rows.append(row_data)

fieldnames = ["reads", "mode", "in_out", "tool", "s", "max_rss", "io_in", "io_out"]

with open(snakemake.output[0], "w") as f:
    writer = csv.DictWriter(f, fieldnames=fieldnames, delimiter="\t")
    writer.writeheader()
    writer.writerows(out_rows)

global_report = "results/all_reports.csv"
file_exists = os.path.isfile(global_report)
with open(global_report, "a") as f:
    writer = csv.DictWriter(f, fieldnames=fieldnames, delimiter=",")
    if not file_exists:
        writer.writeheader()
    writer.writerows(out_rows)
