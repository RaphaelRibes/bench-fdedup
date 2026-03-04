# Snakefile
import os
import sys

configfile: "config.yaml"


READ_TYPE = config.get("benchmark", {}).get("read_type", "SE")

# ============================================================================
# HELPERS
# ============================================================================

def get_tool_exe(tool_name):
    """Retourne le chemin vers le wrapper de l'outil"""
    return f"scripts/wrap_{tool_name}.sh"


def should_run_scenario(tool, scenario_id):
    """Vérifie si un outil supporte un scénario donné"""
    tool_config = next((t for t in config["tools"] if t["name"] == tool),None)
    if not tool_config:
        return False

    scenario_config = next((s for s in config["scenarios"] if s["id"] == scenario_id),None)
    if not scenario_config:
        return False

    # Vérifier support input
    in_compressed = scenario_config["in_ext"].endswith(".gz")
    if in_compressed and not tool_config.get("supports_cin",True):
        return False
    if not in_compressed and not tool_config.get("supports_din",True):
        return False

    # Vérifier support output
    out_compressed = scenario_config["out_ext"].endswith(".gz")
    if out_compressed and not tool_config.get("supports_cout",True):
        return False
    if not out_compressed and not tool_config.get("supports_dout",True):
        return False

    # Fastp special case: peut faire dout via stdout
    if tool == "fastp" and scenario_id == "cin_dout":
        return True  # Workaround avec stdout

    return True


def get_input_file(wildcards):
    scenario = next((s for s in config["scenarios"] if s["id"] == wildcards.scenario), None)
    if not scenario:
        raise ValueError(f"Scenario {wildcards.scenario} not found")
    base = f"results/simulated_data/{wildcards.reads_millions}M"
    ext = scenario['in_ext']
    if READ_TYPE == "PE":
        return [f"{base}_1{ext}", f"{base}_2{ext}"]
    return f"{base}{ext}"


def get_output_path(wildcards):
    scenario = next((s for s in config["scenarios"] if s["id"] == wildcards.scenario), None)
    if not scenario:
        raise ValueError(f"Scenario {wildcards.scenario} not found")
    base = f"results/simulated_data/{wildcards.reads_millions}M_{wildcards.tool}_{wildcards.scenario}"
    ext = scenario['out_ext']
    if READ_TYPE == "PE":
        return [f"{base}_1{ext}", f"{base}_2{ext}"]
    return f"{base}{ext}"


# ============================================================================
# RULES
# ============================================================================

rule all:
    input:
        # Métriques consolidées
        "results/metrics/consolidated_benchmark.csv",
        # Graphiques pour chaque scénario
        expand("results/plots/comparison_{scenario}.png",
               scenario=[s["id"] for s in config["scenarios"]]),
        # Résumé texte
        "results/summary.txt"

# ----------------------------------------------------------------------------
# SETUP & BUILD
# ----------------------------------------------------------------------------

rule build_fdedup:
    """Compile FDedup depuis le dépôt GitLab"""
    output:
        exe="tools/fdedup/target/release/fdedup",
        stamp="tools/fdedup/.build_complete"
    shell:
        """
        if [ ! -d "tools/fdedup" ]; then
            git clone https://gitlab.etu.umontpellier.fr/rapha-l-ribes-m2-internship/fdedup.git tools/fdedup
        fi
        cd tools/fdedup && cargo build --release
        touch {output.stamp}
        """

rule download_reference:
    """Télécharge le génome de référence HG38"""
    output:
        "resources/hg38.fa"
    shell:
        """
        mkdir -p resources
        if [ ! -f "{output}" ]; then
            wget -q -O {output}.gz \
                "ftp://ftp.ebi.ac.uk/pub/databases/gencode/Gencode_human/release_44/GRCh38.primary_assembly.genome.fa.gz"
            pigz -d {output}.gz
        fi
        """

# ----------------------------------------------------------------------------
# DATA SIMULATION
# ----------------------------------------------------------------------------

# ----------------------------------------------------------------------------
# DATA SIMULATION
# ----------------------------------------------------------------------------

# ----------------------------------------------------------------------------
# DATA SIMULATION
# ----------------------------------------------------------------------------

if READ_TYPE == "PE":
    rule simulate_data:
        """Génère des reads FASTQ réalistes style NovaSeq avec ART-Illumina en mode PE"""
        input:
            ref=config["resources"]["reference"][cite: 10]
        output:
            fq=["results/simulated_data/{reads_millions}M_1.fastq",
                "results/simulated_data/{reads_millions}M_2.fastq"],[cite: 10]
            gz=["results/simulated_data/{reads_millions}M_1.fastq.gz","results/simulated_data/{reads_millions}M_2.fastq.gz"][cite: 10]
        params:
            reads_millions="{reads_millions}",[cite: 10]
            read_len=config["benchmark"]["read_length"],[cite: 10]
            seed=config["benchmark"]["seed"][cite: 10]
        resources:
            mem_mb=8000,[cite: 11]
            time_min=60[cite: 11]
        log:
            "results/logs/simulate_{reads_millions}M.log"[cite: 11]
        shell:
            r"""
            set -e [cite: 11]

            mkdir -p results/simulated_data [cite: 12]
            mkdir -p tools/ART [cite: 12]

            num_pairs=$(echo "{params.reads_millions} * 1000000 / 2" | bc) [cite: 13]
            cov=$(awk -v pairs="$num_pairs" -v len="{params.read_len}" 'BEGIN {{ printf "%.4f", (pairs * 2 * len * 1.5) / 3200000000 }}') [cite: 13]

            art_illumina \
                -ss HS25 \
                -i {input.ref} \
                -p \
                -l {params.read_len} \
                -f $cov \
                -m 500 \
                -s 10 \
                -rs {params.seed} \
                -o results/simulated_data/tmp_{params.reads_millions}M [cite: 14, 15]

            lines=$(echo "$num_pairs * 4" | bc) [cite: 15, 16]
            head -n $lines results/simulated_data/tmp_{params.reads_millions}M_1.fq > {output.fq[0]} [cite: 16]
            head -n $lines results/simulated_data/tmp_{params.reads_millions}M_2.fq > {output.fq[1]} [cite: 16]

            pigz -p 2 -c {output.fq[0]} > {output.gz[0]} [cite: 16]
            pigz -p 2 -c {output.fq[1]} > {output.gz[1]} [cite: 16]

            rm -f results/simulated_data/tmp_{params.reads_millions}M* [cite: 16, 17]
            """
else:
    rule simulate_data:
        """Génère des reads FASTQ réalistes style NovaSeq avec ART-Illumina en mode SE"""
        input:
            ref=config["resources"]["reference"][cite: 17]
        output:
            fq="results/simulated_data/{reads_millions}M.fastq",[cite: 17]
            gz="results/simulated_data/{reads_millions}M.fastq.gz"[cite: 17]
        params:
            reads_millions="{reads_millions}",[cite: 18]
            read_len=config["benchmark"]["read_length"],[cite: 18]
            seed=config["benchmark"]["seed"][cite: 18]
        resources:
            mem_mb=8000,[cite: 18]
            time_min=60[cite: 18]
        log:
            "results/logs/simulate_{reads_millions}M.log"[cite: 18]
        shell:
            r"""
            set -e [cite: 19]

            mkdir -p results/simulated_data [cite: 19]
            mkdir -p tools/ART [cite: 19]

            num_reads=$(echo "{params.reads_millions} * 1000000" | bc) [cite: 20]
            cov=$(awk -v reads="$num_reads" -v len="{params.read_len}" 'BEGIN {{ printf "%.4f", (reads * len * 1.5) / 3200000000 }}') [cite: 20]

            art_illumina \
                -ss HS25 \
                -i {input.ref} \
                -l {params.read_len} \
                -f $cov \
                -rs {params.seed} \
                -o results/simulated_data/tmp_{params.reads_millions}M 

            lines=$(echo "$num_reads * 4" | bc) [cite: 22]

            if [ -f "results/simulated_data/tmp_{params.reads_millions}M_1.fq" ]; then [cite: 23]
                cat results/simulated_data/tmp_{params.reads_millions}M_1.fq \
                    results/simulated_data/tmp_{params.reads_millions}M_2.fq | head -n $lines > {output.fq} [cite: 23, 24]
            elif [ -f "results/simulated_data/tmp_{params.reads_millions}M.fq" ]; then [cite: 24, 25]
                head -n $lines results/simulated_data/tmp_{params.reads_millions}M.fq > {output.fq} [cite: 25]
            fi [cite: 25]

            pigz -p 4 -c {output.fq} > {output.gz} [cite: 25]
            rm -f results/simulated_data/tmp_{params.reads_millions}M* [cite: 25]
            """
# ----------------------------------------------------------------------------
# BENCHMARKING
# ----------------------------------------------------------------------------
# Règle benchmark_tool
rule benchmark_tool:
    input:
        inp=get_input_file,
        wrapper=lambda wildcards: get_tool_exe(wildcards.tool)
    output:
        log="results/logs/{tool}/{reads_millions}M_{scenario}.log",
        time_log="results/logs/{tool}/{reads_millions}M_{scenario}.time",
        metrics="results/metrics/{tool}/{reads_millions}M_{scenario}.csv"
    params:
        tool="{tool}",
        reads_millions="{reads_millions}",
        scenario="{scenario}"
    resources:
        mem_mb=config["resources"]["max_ram_mb"],
        time_min=180,
        cpus_per_task=1
    run:
        import subprocess
        import os

        # Vérifier si le scénario est supporté
        if not should_run_scenario(wildcards.tool, wildcards.scenario):
            with open(output.metrics, 'w') as f:
                f.write("tool,reads_millions,scenario,ram_gb,status,time_sec\n")
                f.write(f"{wildcards.tool},{wildcards.reads_millions},{wildcards.scenario},NaN,NOT_SUPPORTED,0\n")
            with open(output.log, 'w') as f:
                f.write(f"Scenario {wildcards.scenario} not supported by {wildcards.tool}\n")
            with open(output.time_log, 'w') as f:
                f.write("")
            return

        out_paths = get_output_path(wildcards)
        out_paths_str = ",".join(out_paths) if isinstance(out_paths, list) else out_paths
        inp_paths_str = ",".join(input.inp) if isinstance(input.inp, list) else input.inp

        cmd = [
            input.wrapper,
            inp_paths_str,
            out_paths_str,
            output.metrics,
            output.log,
            wildcards.reads_millions,
            wildcards.scenario
        ]

        try:
            result = subprocess.run(
                cmd,
                capture_output=True,
                text=True,
                timeout=10800
            )
            with open(output.log, 'a') as f:
                f.write(result.stdout)
                f.write(result.stderr)
        except subprocess.TimeoutExpired:
            with open(output.log, 'a') as f:
                f.write("\nTIMEOUT: Execution exceeded 3 hours\n")
            with open(output.metrics, 'w') as f:
                f.write("tool,reads_millions,scenario,ram_gb,status,time_sec\n")
                f.write(f"{wildcards.tool},{wildcards.reads_millions},{wildcards.scenario},NaN,TIMEOUT,0\n")
        except Exception as e:
            with open(output.log, 'a') as f:
                f.write(f"\nERROR: {str(e)}\n")
        finally:
            # We don't use temp() on out_fastq in output list because we clean explicitly here to support variable counts (PE vs SE)
            if isinstance(out_paths, list):
                for p in out_paths:
                    if p.endswith('.fastq') and os.path.exists(p): os.remove(p)
            else:
                if isinstance(out_paths, str) and out_paths.endswith('.fastq') and os.path.exists(out_paths): os.remove(out_paths)
# ----------------------------------------------------------------------------
# AGGREGATION
# ----------------------------------------------------------------------------

rule aggregate_results:
    input:
        expand(
            "results/metrics/{tool}/{reads_millions}M_{scenario}.csv",
            tool=[t["name"] for t in config["tools"]],
            reads_millions=config["reads_millions"],  # ← CORRECTION
            scenario=[s["id"] for s in config["scenarios"]]
        )
    output:
        "results/metrics/consolidated_benchmark.csv"
    script:
        "scripts/aggregate_results.py"

# ----------------------------------------------------------------------------
# PLOTTING
# ----------------------------------------------------------------------------

rule plot_comparison:
    """Génère les graphiques de comparaison par scénario"""
    input:
        "results/metrics/consolidated_benchmark.csv"
    output:
        "results/plots/comparison_{scenario}.png"
    params:
        scenario="{scenario}"
    script:
        "scripts/plot_results.py"

rule generate_summary:
    """Génère un résumé texte du benchmark"""
    input:
        "results/metrics/consolidated_benchmark.csv"
    output:
        "results/summary.txt"
    script:
        "scripts/generate_summary.py"