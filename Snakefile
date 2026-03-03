# Snakefile
import os
import sys

configfile: "config.yaml"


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
    """Détermine le fichier d'entrée selon le scénario"""
    scenario = next((s for s in config["scenarios"] if s["id"] == wildcards.scenario),None)
    if not scenario:
        raise ValueError(f"Scenario {wildcards.scenario} not found")
    return f"results/simulated_data/{wildcards.size_gb}GB{scenario['in_ext']}"


def get_output_path(wildcards):
    """Détermine le chemin de sortie selon le scénario"""
    scenario = next((s for s in config["scenarios"] if s["id"] == wildcards.scenario),None)
    if not scenario:
        raise ValueError(f"Scenario {wildcards.scenario} not found")
    return f"results/simulated_data/{wildcards.size_gb}GB{wildcards.tool}{scenario['out_ext']}"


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
    conda:
        "pixi.toml"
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
    conda:
        "pixi.toml"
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

rule simulate_data:
    """Génère des reads FASTQ réalistes style NovaSeq avec ART-Illumina"""
    input:
        ref=config["resources"]["reference"]
    output:
        fq="results/simulated_data/{size_gb}GB.fastq",
        gz="results/simulated_data/{size_gb}GB.fastq.gz"
    params:
        size_gb="{size_gb}",
        read_len=config["benchmark"]["read_length"],
        seed=config["benchmark"]["seed"],
        # Chemin relatif vers le profil de qualité
        qprof="tools/ART/QualProfileHS25.txt"
    conda:
        "pixi.toml"
    resources:
        mem_mb=8000,
        time_min=60
    shell:
        """
        mkdir -p results/simulated_data
        mkdir -p tools/ART

        # Télécharger le profil de qualité s'il n'existe pas
        if [ ! -f "{params.qprof}" ]; then
            wget -q -O "{params.qprof}" \
                "https://raw.githubusercontent.com/nh13/ART/master/QualProfileHS25.txt"
        fi

        # Calcul du nombre de reads nécessaire pour atteindre la taille cible
        bytes_per_read=354
        target_bytes=$(echo "{params.size_gb} * 1073741824" | bc)
        num_reads=$(echo "$target_bytes / $bytes_per_read" | bc)

        # ART-Illumina simulation
        art_illumina \
            -ss HS25 \
            -i {input.ref} \
            -p \
            -l {params.read_len} \
            -f {params.size_gb} \
            -m 500 \
            -s 10 \
            -rs {params.seed} \
            -o results/simulated_data/tmp_{params.size_gb}GB \
            --qprof {params.qprof} \
            2>/dev/null || true

        # ART génère _1.fq et _2.fq, on concatène pour SE benchmark
        if [ -f "results/simulated_data/tmp_{params.size_gb}GB_1.fq" ]; then
            cat results/simulated_data/tmp_{params.size_gb}GB_1.fq \
                results/simulated_data/tmp_{params.size_gb}GB_2.fq \
                > {output.fq}
        else
            cat results/simulated_data/tmp_{params.size_gb}GB.fq > {output.fq}
        fi

        # Compression
        pigz -p 4 -c {output.fq} > {output.gz}

        # Nettoyage fichiers temporaires ART
        rm -f results/simulated_data/tmp_{params.size_gb}GB*

        echo "Simulation complete: {params.size_gb}GB"
        """
# ----------------------------------------------------------------------------
# BENCHMARKING
# ----------------------------------------------------------------------------

rule benchmark_tool:
    """Exécute le benchmark pour un outil, une taille et un scénario donnés"""
    input:
        inp=lambda wildcards: get_input_file(wildcards),
        wrapper=get_tool_exe
    output:
        log="results/logs/{tool}/{size_gb}GB_{scenario}.log",
        time_log="results/logs/{tool}/{size_gb}GB_{scenario}.time",
        metrics="results/metrics/{tool}/{size_gb}GB_{scenario}.csv",
        out_fastq=temp("results/simulated_data/{size_gb}GB_{tool}.fastq")
    params:
        tool="{tool}",
        size_gb="{size_gb}",
        scenario="{scenario}",
        out_path=lambda wildcards: f"results/simulated_data/{wildcards.size_gb}GB_{wildcards.tool}{wildcards.scenario.split('_')[2]}.fastq" if '_cout' in wildcards.scenario else f"results/simulated_data/{wildcards.size_gb}GB_{wildcards.tool}.fastq"
    resources:
        mem_mb=config["resources"]["max_ram_mb"],
        time_min=180
    conda:
        "pixi.toml"
    run:
        import subprocess
        import os
        import re

        # Vérifier si le scénario est supporté
        if not should_run_scenario(wildcards.tool,wildcards.scenario):
            # Écrire un CSV avec N/A
            with open(output.metrics,'w') as f:
                f.write("tool,size_gb,scenario,ram_gb,status,time_sec\n")
                f.write(f"{wildcards.tool},{wildcards.size_gb},{wildcards.scenario},NaN,NOT_SUPPORTED,0\n")
            # Créer des fichiers logs vides pour éviter les erreurs Snakemake
            with open(output.log,'w') as f:
                f.write(f"Scenario {wildcards.scenario} not supported by {wildcards.tool}\n")
            with open(output.time_log,'w') as f:
                f.write("")
            return

        # Déterminer l'extension de sortie selon le scénario
        scenario_config = next((s for s in config["scenarios"] if s["id"] == wildcards.scenario),None)
        out_ext = scenario_config["out_ext"] if scenario_config else ".fastq"
        out_path = f"results/simulated_data/{wildcards.size_gb}GB_{wildcards.tool}{out_ext}"

        # Commande du wrapper
        cmd = [
            input.wrapper,
            input.inp,
            out_path,
            output.metrics,
            output.log,
            wildcards.size_gb,
            wildcards.scenario
        ]

        # Exécution
        try:
            result = subprocess.run(
                cmd,
                capture_output=True,
                text=True,
                timeout=10800  # 3 heures max
            )

            # Écrire logs
            with open(output.log,'a') as f:
                f.write(result.stdout)
                f.write(result.stderr)

        except subprocess.TimeoutExpired:
            with open(output.log,'a') as f:
                f.write("\nTIMEOUT: Execution exceeded 3 hours\n")
            # Écrire métrique timeout
            with open(output.metrics,'w') as f:
                f.write("tool,size_gb,scenario,ram_gb,status,time_sec\n")
                f.write(f"{wildcards.tool},{wildcards.size_gb},{wildcards.scenario},NaN,TIMEOUT,0\n")
        except Exception as e:
            with open(output.log,'a') as f:
                f.write(f"\nERROR: {str(e)}\n")

# ----------------------------------------------------------------------------
# AGGREGATION
# ----------------------------------------------------------------------------

rule aggregate_results:
    """Consolide toutes les métriques en un seul fichier CSV"""
    input:
        expand(
            "results/metrics/{tool}/{size_gb}GB_{scenario}.csv",
            tool=[t["name"] for t in config["tools"]],
            size_gb=config["sizes_gb"],
            scenario=[s["id"] for s in config["scenarios"]]
        )
    output:
        "results/metrics/consolidated_benchmark.csv"
    conda:
        "pixi.toml"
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
    conda:
        "pixi.toml"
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