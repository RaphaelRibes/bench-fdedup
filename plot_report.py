import pandas as pd
import matplotlib.pyplot as plt
import seaborn as sns
import os

input_file = "results/all_reports.csv"
output_file = snakemake.output[0]

if not os.path.exists(input_file):
    # Create empty plot if no data
    fig, ax = plt.subplots()
    ax.text(0.5, 0.5, 'No data available yet', horizontalalignment='center', verticalalignment='center')
    plt.savefig(output_file)
    exit(0)

df = pd.read_csv(input_file)

# Filter out failed runs
df = df[df['s'] != 'Failed']
df = df[df['s'] != 'OOM']

# Convert columns to appropriate types
df['s'] = pd.to_numeric(df['s'], errors='coerce')
df['max_rss'] = pd.to_numeric(df['max_rss'], errors='coerce')
df['reads'] = pd.to_numeric(df['reads'], errors='coerce')
df['io_in'] = pd.to_numeric(df['io_in'], errors='coerce')
df['io_out'] = pd.to_numeric(df['io_out'], errors='coerce')

# Total IO is the sum of input and output IO
df['total_io'] = df['io_in'] + df['io_out']

# Create a combined category for x-axis to distinguish runs
df['run_type'] = df['reads'].astype(str) + "M|" + df['mode'] + "|" + df['in_out']

sns.set_theme(style="whitegrid")

# Create figure with 3 subplots (CPU time, Max RSS, and Total IO)
fig, (ax1, ax2, ax3) = plt.subplots(1, 3, figsize=(22, 6))

# Plot CPU Time
sns.boxplot(data=df, x="run_type", y="s", hue="tool", ax=ax1)
ax1.set_title("CPU Time (seconds)")
ax1.set_xlabel("Run Type (Reads | Mode | In/Out)")
ax1.set_ylabel("Time (s)")
ax1.tick_params(axis='x', rotation=45)

# Plot Max RSS
sns.boxplot(data=df, x="run_type", y="max_rss", hue="tool", ax=ax2)
ax2.set_title("Maximum Memory Usage (MB)")
ax2.set_xlabel("Run Type (Reads | Mode | In/Out)")
ax2.set_ylabel("Memory (MB)")
ax2.tick_params(axis='x', rotation=45)

# Plot Total IO
sns.boxplot(data=df, x="run_type", y="total_io", hue="tool", ax=ax3)
ax3.set_title("Total I/O (MB)")
ax3.set_xlabel("Run Type (Reads | Mode | In/Out)")
ax3.set_ylabel("I/O (MB)")
ax3.tick_params(axis='x', rotation=45)

plt.tight_layout()
plt.savefig(output_file, dpi=300)
