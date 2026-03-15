import os
import yaml

configfile: "config/config.yaml"

VOLUMES = config.get("Mreads", [1])
if isinstance(VOLUMES, (int, float)):
    VOLUMES = [VOLUMES]

_paired_raw = config.get("Paired", False)
PAIRED = str(_paired_raw).lower() == "true"
IN_FORMAT = config.get("InFormat", "fastq")
OUT_FORMAT = config.get("OutFormat", "fastq")
RUNS = int(config.get("Runs", 5))

PAIRED_STR = "paired" if PAIRED else "single"
IN_OUT_STR = ("c" if IN_FORMAT == "fastq.gz" else "d") + ("c" if OUT_FORMAT == "fastq.gz" else "d")
BASE_PATH = "{mreads}M_" + f"{PAIRED_STR}_{IN_OUT_STR}"

def get_base_path(wildcards):
    return f"{wildcards.mreads}M_{PAIRED_STR}_{IN_OUT_STR}"

# Core tools that handle both single and paired-end natively
TOOLS = ["fdedup_h64", "fdedup_h128", "fastp", "clumpify", "prinseqpp", "cdhitdup"]

if not PAIRED: TOOLS.append("seqkit")
if PAIRED and IN_FORMAT == "fastq" and OUT_FORMAT == "fastq": TOOLS.append("fastuniq")

rule all:
    resources:
        cpus_per_task=1,
        mem_mb=2000
    input:
        expand("results/{mreads}M_{paired}_{in_out}/report.tsv", mreads=VOLUMES, paired=PAIRED_STR, in_out=IN_OUT_STR),
        expand("results/{mreads}M_{paired}_{in_out}/performance_plot.png", mreads=VOLUMES, paired=PAIRED_STR, in_out=IN_OUT_STR),
        expand("results/{mreads}M_{paired}_{in_out}/duplication_rates.tsv", mreads=VOLUMES, paired=PAIRED_STR, in_out=IN_OUT_STR)

rule download_reference:
    output:
        "reference/GRCh38.fna.gz"
    resources:
        cpus_per_task=1,
        mem_mb=2000
    shell:
        "wget -O {output} https://ftp.ncbi.nlm.nih.gov/genomes/all/GCF/000/001/405/GCF_000001405.40_GRCh38.p14/GCF_000001405.40_GRCh38.p14_genomic.fna.gz"

rule generate_reads:
    input:
        "reference/GRCh38.fna.gz"
    output:
        r1=temp("generated_reads/{mreads}M_" + f"{PAIRED_STR}_{IN_OUT_STR}/R1.{IN_FORMAT}"),
        r2=temp("generated_reads/{mreads}M_" + f"{PAIRED_STR}_{IN_OUT_STR}/R2.{IN_FORMAT}") if PAIRED else []
    resources:
        cpus_per_task=1,
        mem_mb=32000
    run:
        # Calculate exactly how many reads need to be unique vs duplicated
        NUM_FRAGMENTS = int(float(wildcards.mreads) * 1000000)
        DUP_RATE = 0.10
        NUM_UNIQUE = int(NUM_FRAGMENTS * (1 - DUP_RATE))
        NUM_DUPES = NUM_FRAGMENTS - NUM_UNIQUE
        LINES_TO_DUP = NUM_DUPES * 4

        if PAIRED:
            shell(
                """
                # Generate the 90% unique reads
                wgsim -N {NUM_UNIQUE} -1 150 -2 150 {input} {output.r1}.tmp {output.r2}.tmp

                # Grab the first 10% of reads and append them to the end of the file
                head -n {LINES_TO_DUP} {output.r1}.tmp >> {output.r1}.tmp
                head -n {LINES_TO_DUP} {output.r2}.tmp >> {output.r2}.tmp

                # Strip the /1 and /2 suffixes from the FASTQ headers (line 1, 5, 9, etc.)
                sed -i '1~4s|/1$||' {output.r1}.tmp
                sed -i '1~4s|/2$||' {output.r2}.tmp

                if [ "{IN_FORMAT}" = "fastq.gz" ]; then
                    gzip -c {output.r1}.tmp > {output.r1}
                    gzip -c {output.r2}.tmp > {output.r2}
                else
                    mv {output.r1}.tmp {output.r1}
                    mv {output.r2}.tmp {output.r2}
                fi
                rm -f {output.r1}.tmp {output.r2}.tmp
                """
            )
        else:
            shell(
                """
                # Generate the 90% unique reads
                wgsim -N {NUM_UNIQUE} -1 150 {input} {output.r1}.tmp /dev/null

                # Grab the first 10% of reads and append them to the end of the file
                head -n {LINES_TO_DUP} {output.r1}.tmp >> {output.r1}.tmp

                if [ "{IN_FORMAT}" = "fastq.gz" ]; then
                    gzip -c {output.r1}.tmp > {output.r1}
                else
                    mv {output.r1}.tmp {output.r1}
                fi
                rm -f {output.r1}.tmp
                """
            )

rule install_fdedup:
    output:
        "fdedup/target/release/fdedup"
    resources:
        cpus_per_task=1,
        mem_mb=2000
    shell:
        """
        if [ ! -d "fdedup/.git" ]; then
            rm -rf fdedup
            git clone https://gitlab.etu.umontpellier.fr/rapha-l-ribes-m2-internship/fdedup.git
        fi
        cd fdedup
        RUSTFLAGS="-C linker=$CC" cargo build --release
        """

def get_eval_inputs(wildcards):
    inputs = {"bin": "fdedup/target/release/fdedup"}
    # Derive the out format from the wildcard "c" or "d"
    out_fmt = "fastq.gz" if wildcards.in_out[1] == "c" else "fastq"
    base = f"results/{wildcards.mreads}M_{wildcards.paired}_{wildcards.in_out}/{wildcards.tool}/run_{wildcards.run}"

    inputs["r1"] = f"{base}/R1.{out_fmt}"
    if wildcards.paired == "paired":
        inputs["r2"] = f"{base}/R2.{out_fmt}"
    return inputs


rule eval_leftover_dups:
    input:
        unpack(get_eval_inputs)
    output:
        log="results/{mreads}M_{paired}_{in_out}/{tool}/run_{run}/fdedup_eval.txt"
    resources:
        cpus_per_task=1,
        mem_mb=8000
    shell:
        """
        if [ "{wildcards.tool}" = "fdedup_h128" ]; then
            echo "Duplicates removed: NaN%" > {output.log}
            exit 0
        fi

        if [ "{wildcards.paired}" = "paired" ]; then
            {input.bin} -1 {input.r1} -2 {input.r2} -o /dev/null -p /dev/null -s -v -H 128 > {output.log} 2>&1 || true
        else
            {input.bin} -1 {input.r1} -o /dev/null -s -v -H 128 > {output.log} 2>&1 || true
        fi
        """

rule extract_duplication_rates:
    input:
        tool_logs=expand("results/{{mreads}}M_{{paired}}_{{in_out}}/{tool}/run_{run}/log.txt",tool=TOOLS,run=range(1,RUNS + 1)),
        eval_logs=expand("results/{{mreads}}M_{{paired}}_{{in_out}}/{tool}/run_{run}/fdedup_eval.txt",tool=TOOLS,run=range(1,RUNS + 1))
    output:
        "results/{mreads}M_{paired}_{in_out}/duplication_rates.tsv"
    params:
        tools=TOOLS,
        runs=RUNS
    script:
        "extract_rates.py"

rule fastp:
    input:
        r1=f"generated_reads/{BASE_PATH}/R1.{IN_FORMAT}",
        r2=f"generated_reads/{BASE_PATH}/R2.{IN_FORMAT}" if PAIRED else []
    output:
        r1=temp(f"results/{BASE_PATH}/fastp/run_{{run}}/R1.{OUT_FORMAT}"),
        r2=temp(f"results/{BASE_PATH}/fastp/run_{{run}}/R2.{OUT_FORMAT}") if PAIRED else [],
        status=f"results/{BASE_PATH}/fastp/run_{{run}}/status.txt"
    benchmark:
        f"benchmarks/{BASE_PATH}/fastp_{{run}}.tsv"
    log:
        f"results/{BASE_PATH}/fastp/run_{{run}}/log.txt"
    resources:
        cpus_per_task=1,
        mem_mb=33000
    shell:
        """
        if [ "{PAIRED}" = "True" ]; then
            CMD="fastp -i {input.r1} -I {input.r2} -o {output.r1} -O {output.r2} -D > {log} 2>&1"
            ./tools_runner.sh "$CMD" {output.status} {output.r1} {output.r2}
        else
            CMD="fastp -i {input.r1} -o {output.r1} -D > {log} 2>&1"
            ./tools_runner.sh "$CMD" {output.status} {output.r1}
        fi
        """

rule fdedup_h64:
    input:
        bin="fdedup/target/release/fdedup",
        r1=f"generated_reads/{BASE_PATH}/R1.{IN_FORMAT}",
        r2=f"generated_reads/{BASE_PATH}/R2.{IN_FORMAT}" if PAIRED else []
    output:
        r1=temp(f"results/{BASE_PATH}/fdedup_h64/run_{{run}}/R1.{OUT_FORMAT}"),
        r2=temp(f"results/{BASE_PATH}/fdedup_h64/run_{{run}}/R2.{OUT_FORMAT}") if PAIRED else [],
        status=f"results/{BASE_PATH}/fdedup_h64/run_{{run}}/status.txt"
    benchmark:
        f"benchmarks/{BASE_PATH}/fdedup_h64_{{run}}.tsv"
    log:
        f"results/{BASE_PATH}/fdedup_h64/run_{{run}}/log.txt"
    resources:
        cpus_per_task=1,
        mem_mb=33000
    shell:
        """
        if [ "{PAIRED}" = "True" ]; then
            CMD="{input.bin} -1 {input.r1} -2 {input.r2} -o {output.r1} -p {output.r2} -v -H 64 > {log} 2>&1"
            ./tools_runner.sh "$CMD" {output.status} {output.r1} {output.r2}
        else
            CMD="{input.bin} -1 {input.r1} -o {output.r1} -v -H 64 > {log} 2>&1"
            ./tools_runner.sh "$CMD" {output.status} {output.r1}
        fi
        """

rule fdedup_h128:
    input:
        bin="fdedup/target/release/fdedup",
        r1=f"generated_reads/{BASE_PATH}/R1.{IN_FORMAT}",
        r2=f"generated_reads/{BASE_PATH}/R2.{IN_FORMAT}" if PAIRED else []
    output:
        r1=temp(f"results/{BASE_PATH}/fdedup_h128/run_{{run}}/R1.{OUT_FORMAT}"),
        r2=temp(f"results/{BASE_PATH}/fdedup_h128/run_{{run}}/R2.{OUT_FORMAT}") if PAIRED else [],
        status=f"results/{BASE_PATH}/fdedup_h128/run_{{run}}/status.txt"
    benchmark:
        f"benchmarks/{BASE_PATH}/fdedup_h128_{{run}}.tsv"
    log:
        f"results/{BASE_PATH}/fdedup_h128/run_{{run}}/log.txt"
    resources:
        cpus_per_task=1,
        mem_mb=33000
    shell:
        """
        if [ "{PAIRED}" = "True" ]; then
            CMD="{input.bin} -1 {input.r1} -2 {input.r2} -o {output.r1} -p {output.r2} -v -H 128 > {log} 2>&1"
            ./tools_runner.sh "$CMD" {output.status} {output.r1} {output.r2}
        else
            CMD="{input.bin} -1 {input.r1} -o {output.r1} -v -H 128 > {log} 2>&1"
            ./tools_runner.sh "$CMD" {output.status} {output.r1}
        fi
        """

rule clumpify:
    input:
        r1=f"generated_reads/{BASE_PATH}/R1.{IN_FORMAT}",
        r2=f"generated_reads/{BASE_PATH}/R2.{IN_FORMAT}" if PAIRED else []
    output:
        r1=temp(f"results/{BASE_PATH}/clumpify/run_{{run}}/R1.{OUT_FORMAT}"),
        r2=temp(f"results/{BASE_PATH}/clumpify/run_{{run}}/R2.{OUT_FORMAT}") if PAIRED else [],
        status=f"results/{BASE_PATH}/clumpify/run_{{run}}/status.txt"
    benchmark:
        f"benchmarks/{BASE_PATH}/clumpify_{{run}}.tsv"
    log:
        f"results/{BASE_PATH}/clumpify/run_{{run}}/log.txt"
    resources:
        cpus_per_task=1,
        mem_mb=33000
    shell:
        """
        if [ "{PAIRED}" = "True" ]; then
            CMD="clumpify.sh in={input.r1} in2={input.r2} out={output.r1} out2={output.r2} dedupe=t > {log} 2>&1"
            ./tools_runner.sh "$CMD" {output.status} {output.r1} {output.r2}
        else
            CMD="clumpify.sh in={input.r1} out={output.r1} dedupe=t > {log} 2>&1"
            ./tools_runner.sh "$CMD" {output.status} {output.r1}
        fi
        """

rule seqkit:
    input:
        r1=f"generated_reads/{BASE_PATH}/R1.{IN_FORMAT}"
    output:
        r1=temp(f"results/{BASE_PATH}/seqkit/run_{{run}}/R1.{OUT_FORMAT}"),
        status=f"results/{BASE_PATH}/seqkit/run_{{run}}/status.txt"
    benchmark:
        f"benchmarks/{BASE_PATH}/seqkit_{{run}}.tsv"
    log:
        f"results/{BASE_PATH}/seqkit/run_{{run}}/log.txt"
    resources:
        cpus_per_task=1,
        mem_mb=33000
    shell:
        """
        CMD="seqkit rmdup -s {input.r1} -o {output.r1} -j {threads} > {log} 2>&1"
        ./tools_runner.sh "$CMD" {output.status} {output.r1}
        """

rule fastuniq:
    input:
        r1=f"generated_reads/{BASE_PATH}/R1.fastq",
        r2=f"generated_reads/{BASE_PATH}/R2.fastq"
    output:
        r1=temp(f"results/{BASE_PATH}/fastuniq/run_{{run}}/R1.fastq"),
        r2=temp(f"results/{BASE_PATH}/fastuniq/run_{{run}}/R2.fastq"),
        status=f"results/{BASE_PATH}/fastuniq/run_{{run}}/status.txt"
    benchmark:
        f"benchmarks/{BASE_PATH}/fastuniq_{{run}}.tsv"
    log:
        f"results/{BASE_PATH}/fastuniq/run_{{run}}/log.txt"
    resources:
        cpus_per_task=1,
        mem_mb=33000
    shell:
        """
        LIST="results/{wildcards.mreads}M_{PAIRED_STR}_{IN_OUT_STR}/fastuniq/run_{wildcards.run}/fq_list.txt"
        mkdir -p "results/{wildcards.mreads}M_{PAIRED_STR}_{IN_OUT_STR}/fastuniq/run_{wildcards.run}"
        echo "{input.r1}" > $LIST
        echo "{input.r2}" >> $LIST
        CMD="fastuniq -i $LIST -t q -o {output.r1} -p {output.r2} > {log} 2>&1"
        ./tools_runner.sh "$CMD" {output.status} {output.r1} {output.r2}
        """

rule prinseqpp:
    input:
        r1=f"generated_reads/{BASE_PATH}/R1.{IN_FORMAT}",
        r2=f"generated_reads/{BASE_PATH}/R2.{IN_FORMAT}" if PAIRED else []
    output:
        r1=temp(f"results/{BASE_PATH}/prinseqpp/run_{{run}}/R1.{OUT_FORMAT}"),
        r2=temp(f"results/{BASE_PATH}/prinseqpp/run_{{run}}/R2.{OUT_FORMAT}") if PAIRED else [],
        status=f"results/{BASE_PATH}/prinseqpp/run_{{run}}/status.txt"
    benchmark:
        f"benchmarks/{BASE_PATH}/prinseqpp_{{run}}.tsv"
    log:
        f"results/{BASE_PATH}/prinseqpp/run_{{run}}/log.txt"
    resources:
        cpus_per_task=1,
        mem_mb=33000
    shell:
        """
        GZ_FLAG=""
        if [ "{OUT_FORMAT}" = "fastq.gz" ]; then
            GZ_FLAG="-out_gz"
        fi
        if [ "{PAIRED}" = "True" ]; then
            CMD="prinseq++ -fastq {input.r1} -fastq2 {input.r2} -out_good {output.r1} -out_good2 {output.r2} -out_single /dev/null -out_single2 /dev/null -out_bad /dev/null -out_bad2 /dev/null --VERBOSE 2 -derep $GZ_FLAG > {log} 2>&1"
            ./tools_runner.sh "$CMD" {output.status} {output.r1} {output.r2}
        else
            CMD="prinseq++ -fastq {input.r1} -out_good {output.r1} -out_bad /dev/null --VERBOSE 2 -derep $GZ_FLAG > {log} 2>&1"
            ./tools_runner.sh "$CMD" {output.status} {output.r1}
        fi
        """

rule cdhitdup:
    input:
        r1=f"generated_reads/{BASE_PATH}/R1.{IN_FORMAT}",
        r2=f"generated_reads/{BASE_PATH}/R2.{IN_FORMAT}" if PAIRED else []
    output:
        r1=temp(f"results/{BASE_PATH}/cdhitdup/run_{{run}}/R1.{OUT_FORMAT}"),
        r2=temp(f"results/{BASE_PATH}/cdhitdup/run_{{run}}/R2.{OUT_FORMAT}") if PAIRED else [],
        status=f"results/{BASE_PATH}/cdhitdup/run_{{run}}/status.txt"
    benchmark:
        f"benchmarks/{BASE_PATH}/cdhitdup_{{run}}.tsv"
    log:
        f"results/{BASE_PATH}/cdhitdup/run_{{run}}/log.txt"
    resources:
        cpus_per_task=1,
        mem_mb=33000
    shell:
        """
        if [ "{PAIRED}" = "True" ]; then
            CMD="cd-hit-dup -i {input.r1} -i2 {input.r2} -o {output.r1} -o2 {output.r2} > {log} 2>&1"
            ./tools_runner.sh "$CMD" {output.status} {output.r1} {output.r2}
        else
            CMD="cd-hit-dup -i {input.r1} -o {output.r1} > {log} 2>&1"
            ./tools_runner.sh "$CMD" {output.status} {output.r1}
        fi
        # Clean up cluster files created by cd-hit-dup
        rm -f {output.r1}.clstr {output.r2}.clstr 2>/dev/null || true
        """

rule report:
    input:
        status=expand("results/{mreads}M_" + f"{PAIRED_STR}_{IN_OUT_STR}/" + "{tool}/run_{run}/status.txt", mreads=VOLUMES, tool=TOOLS, run=range(1, RUNS + 1)),
        benchmarks=expand("benchmarks/{mreads}M_" + f"{PAIRED_STR}_{IN_OUT_STR}/" + "{tool}_{run}.tsv", mreads=VOLUMES, tool=TOOLS, run=range(1, RUNS + 1))
    output:
        f"results/{BASE_PATH}/report.tsv"
    params:
        tools=TOOLS,
        runs=RUNS,
        mreads=lambda wildcards: wildcards.mreads,
        paired=PAIRED_STR,
        in_out=IN_OUT_STR,
        config_path=lambda wildcards: f"{wildcards.mreads}M_{PAIRED_STR}_{IN_OUT_STR}"
    resources:
        cpus_per_task=1,
        mem_mb=2000
    script:
        "generate_report.py"

rule plot:
    input:
        report=f"results/{{BASE_PATH}}/report.tsv",
        rates=f"results/{{BASE_PATH}}/duplication_rates.tsv"
    output:
        f"results/{{BASE_PATH}}/performance_plot.png"
    script:
        "plot_report.py"
