import pandas as pd
import matplotlib.pyplot as plt
import seaborn as sns
import os
import glob

input_file = "results/all_reports.csv"
output_file = snakemake.output[0]

if not os.path.exists(input_file):
    # Create empty plot if no data
    fig, ax = plt.subplots()
    ax.text(0.5, 0.5, 'No data available yet', horizontalalignment='center', verticalalignment='center')
    plt.savefig(output_file)
    exit(0)

# --- Process Performance Data ---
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

# Create a combined category for x-axis
df['run_type'] = df['reads'].astype(str) + "M|" + df['mode'] + "|" + df['in_out']

# --- Process Duplication Rates Data ---
rates_files = glob.glob("results/*/duplication_rates.tsv")
rates_list = []

for f in rates_files:
    try:
        rates_list.append(pd.read_csv(f, sep='\t'))
    except Exception:
        pass

if rates_list:
    df_rates = pd.concat(rates_list, ignore_index=True)
    df_rates['fdedup_rate'] = pd.to_numeric(df_rates['fdedup_rate'], errors='coerce')
    df_rates['run_type'] = df_rates['reads'].astype(str) + "M|" + df_rates['mode'] + "|" + df_rates['in_out']
else:
    df_rates = pd.DataFrame(columns=['run_type', 'fdedup_rate', 'tool'])

# --- Plotting ---
sns.set_theme(style="whitegrid")

# Create figure with 4 subplots
fig, axes = plt.subplots(1, 4, figsize=(28, 6))

# 1. CPU Time
sns.boxplot(data=df, x="run_type", y="s", hue="tool", ax=axes[0])
axes[0].set_title("CPU Time (seconds)")
axes[0].set_ylabel("Time (s)")

# 2. Max RSS
sns.boxplot(data=df, x="run_type", y="max_rss", hue="tool", ax=axes[1])
axes[1].set_title("Maximum Memory Usage (MB)")
axes[1].set_ylabel("Memory (MB)")

# 3. Total IO
sns.boxplot(data=df, x="run_type", y="total_io", hue="tool", ax=axes[2])
axes[2].set_title("Total I/O (MB)")
axes[2].set_ylabel("I/O (MB)")

# 4. Residual Duplication Rate
if not df_rates.empty:
    sns.boxplot(data=df_rates, x="run_type", y="fdedup_rate", hue="tool", ax=axes[3])
else:
    axes[3].text(0.5, 0.5, 'No duplication rate data available', horizontalalignment='center',
                 verticalalignment='center')

axes[3].set_title("Residual Duplicates (Evaluated by FDedup)")
axes[3].set_ylabel("Remaining Duplicates (%)")

# Apply formatting to all axes
for ax in axes:
    ax.set_xlabel("Run Type (Reads | Mode | In/Out)")
    ax.tick_params(axis='x', rotation=45)

plt.tight_layout()
plt.savefig(output_file, dpi=300)