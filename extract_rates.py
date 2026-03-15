import re
import csv
import sys

# Snakemake variables
mreads = snakemake.wildcards.mreads
total_fragments = float(mreads) * 1000000
tools = snakemake.params.tools
runs = snakemake.params.runs
output_file = snakemake.output[0]

results = []

for tool in tools:
    for run in range(1, runs + 1):
        base_path = f"results/{snakemake.wildcards.mreads}M_{snakemake.wildcards.paired}_{snakemake.wildcards.in_out}/{tool}/run_{run}"
        tool_log = f"{base_path}/log.txt"
        eval_log = f"{base_path}/fdedup_eval.txt"

        tool_rate = "NaN"
        fdedup_rate = "NaN"

        # Parse FDedup H128 Evaluation Log
        try:
            with open(eval_log, 'r') as f:
                match = re.search(r"Duplicates removed:\s*([\d.]+)%", f.read())
                if match:
                    fdedup_rate = match.group(1)
        except FileNotFoundError:
            pass

        # Parse Tool Output Log
        try:
            with open(tool_log, 'r') as f:
                content = f.read()
                lines = content.split('\n')

                if tool == "fastp" or tool.startswith("fdedup"):
                    match = re.search(r"(?:Duplication rate|Duplicates removed):\s*([\d.]+)%", content)
                    if match: tool_rate = match.group(1)

                elif tool == "clumpify":
                    matches = re.findall(r"Duplicates Found:\s+\d+\s+([\d.]+)%", content)
                    if matches: tool_rate = matches[-1]

                elif tool == "seqkit":
                    match = re.search(r"\[INFO\]\s+(\d+)\s+duplicated records removed", content)
                    if match:
                        removed = int(match.group(1))
                        tool_rate = f"{(removed / total_fragments) * 100:.3f}"

                elif tool == "prinseqpp":
                    # Extract only lines that are purely digits to avoid shifting from stderr warnings
                    num_lines = [line.strip() for line in lines if line.strip().isdigit()]
                    if len(num_lines) >= 9:
                        removed = int(num_lines[8])
                        tool_rate = f"{(removed / total_fragments) * 100:.3f}"

                elif tool == "cdhitdup":
                    reads_match = re.search(r"Number of reads:\s*(\d+)", content)
                    clusters_match = re.search(r"Number of clusters found:\s*(\d+)", content)
                    if reads_match and clusters_match:
                        reads = int(reads_match.group(1))
                        clusters = int(clusters_match.group(1))
                        if reads > 0:
                            tool_rate = f"{((reads - clusters) / reads) * 100:.3f}"

                elif tool == "fastuniq":
                    matches = re.findall(r"Input Reads:\s*(\d+).*?Unique Reads:\s*(\d+)", content, re.DOTALL)
                    if matches:
                        total, unique = map(int, matches[-1])
                        if total > 0:
                            tool_rate = f"{((total - unique) / total) * 100:.3f}"
        except FileNotFoundError:
            pass

        results.append({
            "reads": mreads,
            "mode": snakemake.wildcards.paired,
            "in_out": snakemake.wildcards.in_out,
            "tool": tool,
            "run": run,
            "tool_rate": tool_rate,
            "fdedup_rate": fdedup_rate
        })

with open(output_file, 'w', newline='') as f:
    writer = csv.DictWriter(f, fieldnames=["reads", "mode", "in_out", "tool", "run", "tool_rate", "fdedup_rate"],
                            delimiter="\t")
    writer.writeheader()
    writer.writerows(results)