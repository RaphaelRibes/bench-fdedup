import re
import csv
import sys

# Snakemake variables
mreads = snakemake.wildcards.mreads
total_fragments = float(mreads) * 1000000
tools = snakemake.params.tools
runs = snakemake.params.runs
output_file = snakemake.output[0]

# Strip ANSI escape codes from a string
def strip_ansi(text):
    return re.sub(r'\x1b\[[0-9;]*[mGKHF]', '', text)

results = []

for tool in tools:
    for run in range(1, runs + 1):
        base_path = f"results/{snakemake.wildcards.mreads}M_{snakemake.wildcards.paired}_{snakemake.wildcards.in_out}/{tool}/run_{run}"
        tool_log = f"{base_path}/log.txt"
        tool_rate = "NaN"

        # Parse Tool Output Log
        try:
            with open(tool_log, 'r') as f:
                raw_content = f.read()

            # Strip ANSI escape codes for all tools
            content = strip_ansi(raw_content)
            lines = content.split('\n')

            if tool == "fastp" or tool.startswith("fdedup"):
                match = re.search(r"(?:Duplication rate|Duplicates removed)[^:]*:\s*([\d.]+)%", content)
                if match:
                    tool_rate = match.group(1)

            elif tool == "clumpify":
                matches = re.findall(r"Duplicates Found:\s+\d+\s+([\d.]+)%", content)
                if matches:
                    tool_rate = matches[-1]

            elif tool == "seqkit":
                # seqkit rmdup writes e.g. "[INFO] 10011256 duplicated records removed"
                # but with ANSI color codes around [INFO] — stripped above
                match = re.search(r"\[INFO\]\s+(\d+)\s+duplicated records removed", content)
                if match:
                    removed = int(match.group(1))
                    tool_rate = f"{(removed / total_fragments) * 100:.3f}"

            elif tool == "prinseqpp":
                # prinseq++ --VERBOSE 2 prints 17 bare numbers to stderr (captured via 2>&1).
                # Index 8 (0-based) is consistently the number of duplicate reads removed.
                num_lines = [int(line.strip()) for line in lines if line.strip().isdigit()]
                if len(num_lines) >= 9:
                    removed = num_lines[8]
                    if removed > 0 and total_fragments > 0:
                        tool_rate = f"{(removed / total_fragments) * 100:.3f}"

            elif tool == "cdhitdup":
                # cd-hit-dup prints its summary to stdout (captured via > log 2>&1).
                # Expected format:
                #   Number of reads: <n>
                #   Number of clusters found: <n>
                # Duplicates = reads - clusters (each cluster keeps one representative).
                reads_match = re.search(r"Number of reads:\s*(\d+)", content)
                clusters_match = re.search(r"Number of clusters found:\s*(\d+)", content)
                if reads_match and clusters_match:
                    reads = int(reads_match.group(1))
                    clusters = int(clusters_match.group(1))
                    if reads > 0:
                        tool_rate = f"{((reads - clusters) / reads) * 100:.3f}"
                else:
                    # cd-hit-dup may produce no usable log in some configurations.
                    # Fall back to counting reads in the output file if it still exists.
                    import os
                    out_extensions = ["fastq", "fastq.gz", "fq", "fq.gz"]
                    for ext in out_extensions:
                        out_r1 = f"{base_path}/R1.{ext}"
                        if os.path.exists(out_r1):
                            if ext.endswith(".gz"):
                                import gzip
                                count_cmd = f"zcat {out_r1} | wc -l"
                            else:
                                count_cmd = f"wc -l < {out_r1}"
                            import subprocess
                            result = subprocess.run(count_cmd, shell=True, capture_output=True, text=True)
                            if result.returncode == 0:
                                line_count = int(result.stdout.strip())
                                out_reads = line_count // 4
                                if out_reads > 0 and total_fragments > 0:
                                    removed = total_fragments - out_reads
                                    tool_rate = f"{(removed / total_fragments) * 100:.3f}"
                            break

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
            "tool_rate": tool_rate
        })

with open(output_file, 'w', newline='') as f:
    writer = csv.DictWriter(f, fieldnames=["reads", "mode", "in_out", "tool", "run", "tool_rate"],
                            delimiter="\t")
    writer.writeheader()
    writer.writerows(results)