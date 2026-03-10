import os
import yaml

configfile: "config/config.yaml"

MREADS = float(config.get("Mreads", 1))
_paired_raw = config.get("Paired", False)
PAIRED = str(_paired_raw).lower() == "true"
IN_FORMAT = config.get("InFormat", "fastq")
OUT_FORMAT = config.get("OutFormat", "fastq")
RUNS = int(config.get("Runs", 5))

PAIRED_STR = "paired" if PAIRED else "single"
IN_OUT_STR = f"{'c' if IN_FORMAT == 'fastq.gz' else 'd'}{'c' if OUT_FORMAT == 'fastq.gz' else 'd'}"
CONFIG_PATH = f"{MREADS}M_{PAIRED_STR}_{IN_OUT_STR}"

NUM_FRAGMENTS = int(MREADS * 1000000)

# Core tools that handle both single and paired-end natively
TOOLS = ["fdedup", "fastp", "clumpify", "prinseqpp", "cdhitdup"]

if not PAIRED: TOOLS.append("seqkit")
if PAIRED and IN_FORMAT == "fastq" and OUT_FORMAT == "fastq": TOOLS.append("fastuniq")

rule all:
    input:
        f"results/{CONFIG_PATH}/report.tsv",
        f"results/{CONFIG_PATH}/performance_plot.png"

rule download_reference:
    output:
        "reference/GRCh38.fna.gz"
    shell:
        "wget -O {output} https://ftp.ncbi.nlm.nih.gov/genomes/all/GCF/000/001/405/GCF_000001405.40_GRCh38.p14/GCF_000001405.40_GRCh38.p14_genomic.fna.gz"

rule generate_reads:
    input:
        "reference/GRCh38.fna.gz"
    output:
        r1=temp(f"generated_reads/{CONFIG_PATH}/R1.{IN_FORMAT}"),
        r2=temp(f"generated_reads/{CONFIG_PATH}/R2.{IN_FORMAT}") if PAIRED else []
    run:
        # Calculate exactly how many reads need to be unique vs duplicated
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
    shell:
        """
        if [ ! -d "fdedup/.git" ]; then
            rm -rf fdedup
            git clone https://gitlab.etu.umontpellier.fr/rapha-l-ribes-m2-internship/fdedup.git
        fi
        cd fdedup
        RUSTFLAGS="-C linker=$CC" cargo build --release
        """

rule fastp:
    input:
        r1=f"generated_reads/{CONFIG_PATH}/R1.{IN_FORMAT}",
        r2=f"generated_reads/{CONFIG_PATH}/R2.{IN_FORMAT}" if PAIRED else []
    output:
        r1=temp(f"results/{CONFIG_PATH}/fastp/run_{{run}}/R1.{OUT_FORMAT}"),
        r2=temp(f"results/{CONFIG_PATH}/fastp/run_{{run}}/R2.{OUT_FORMAT}") if PAIRED else [],
        status=f"results/{CONFIG_PATH}/fastp/run_{{run}}/status.txt"
    benchmark:
        f"benchmarks/{CONFIG_PATH}/fastp_{{run}}.tsv"
    resources:
        cpus_per_task=1
    shell:
        """
        if [ "{PAIRED}" = "True" ]; then
            CMD="fastp -i {input.r1} -I {input.r2} -o {output.r1} -O {output.r2} -D"
            ./tools_runner.sh "$CMD" {output.status} {output.r1} {output.r2}
        else
            CMD="fastp -i {input.r1} -o {output.r1} -D"
            ./tools_runner.sh "$CMD" {output.status} {output.r1}
        fi
        """

rule fdedup:
    input:
        bin="fdedup/target/release/fdedup",
        r1=f"generated_reads/{CONFIG_PATH}/R1.{IN_FORMAT}",
        r2=f"generated_reads/{CONFIG_PATH}/R2.{IN_FORMAT}" if PAIRED else []
    output:
        r1=temp(f"results/{CONFIG_PATH}/fdedup/run_{{run}}/R1.{OUT_FORMAT}"),
        r2=temp(f"results/{CONFIG_PATH}/fdedup/run_{{run}}/R2.{OUT_FORMAT}") if PAIRED else [],
        status=f"results/{CONFIG_PATH}/fdedup/run_{{run}}/status.txt"
    benchmark:
        f"benchmarks/{CONFIG_PATH}/fdedup_{{run}}.tsv"
    resources:
        cpus_per_task=1
    shell:
        """
            if [ "{PAIRED}" = "True" ]; then
                CMD="{input.bin} -1 {input.r1} -2 {input.r2} -o {output.r1} -p {output.r2}"
                ./tools_runner.sh "$CMD" {output.status} {output.r1} {output.r2}
            else
                CMD="{input.bin} -1 {input.r1} -o {output.r1}"
                ./tools_runner.sh "$CMD" {output.status} {output.r1}
            fi
            """

rule clumpify:
    input:
        r1=f"generated_reads/{CONFIG_PATH}/R1.{IN_FORMAT}",
        r2=f"generated_reads/{CONFIG_PATH}/R2.{IN_FORMAT}" if PAIRED else []
    output:
        r1=temp(f"results/{CONFIG_PATH}/clumpify/run_{{run}}/R1.{OUT_FORMAT}"),
        r2=temp(f"results/{CONFIG_PATH}/clumpify/run_{{run}}/R2.{OUT_FORMAT}") if PAIRED else [],
        status=f"results/{CONFIG_PATH}/clumpify/run_{{run}}/status.txt"
    benchmark:
        f"benchmarks/{CONFIG_PATH}/clumpify_{{run}}.tsv"
    resources:
        cpus_per_task=1
    shell:
        """
        if [ "{PAIRED}" = "True" ]; then
            CMD="clumpify.sh in={input.r1} in2={input.r2} out={output.r1} out2={output.r2} dedupe=t"
            ./tools_runner.sh "$CMD" {output.status} {output.r1} {output.r2}
        else
            CMD="clumpify.sh in={input.r1} out={output.r1} dedupe=t"
            ./tools_runner.sh "$CMD" {output.status} {output.r1}
        fi
        """

rule seqkit:
    input:
        r1=f"generated_reads/{CONFIG_PATH}/R1.{IN_FORMAT}"
    output:
        r1=temp(f"results/{CONFIG_PATH}/seqkit/run_{{run}}/R1.{OUT_FORMAT}"),
        status=f"results/{CONFIG_PATH}/seqkit/run_{{run}}/status.txt"
    benchmark:
        f"benchmarks/{CONFIG_PATH}/seqkit_{{run}}.tsv"
    resources:
        cpus_per_task=1
    shell:
        """
        CMD="seqkit rmdup -s {input.r1} -o {output.r1} -j {threads}"
        ./tools_runner.sh "$CMD" {output.status} {output.r1}
        """

rule fastuniq:
    input:
        r1=f"generated_reads/{CONFIG_PATH}/R1.fastq",
        r2=f"generated_reads/{CONFIG_PATH}/R2.fastq"
    output:
        r1=temp(f"results/{CONFIG_PATH}/fastuniq/run_{{run}}/R1.fastq"),
        r2=temp(f"results/{CONFIG_PATH}/fastuniq/run_{{run}}/R2.fastq"),
        status=f"results/{CONFIG_PATH}/fastuniq/run_{{run}}/status.txt"
    benchmark:
        f"benchmarks/{CONFIG_PATH}/fastuniq_{{run}}.tsv"
    resources:
        cpus_per_task=1
    shell:
        """
        LIST="results/{CONFIG_PATH}/fastuniq/run_{wildcards.run}/fq_list.txt"
        mkdir -p results/{CONFIG_PATH}/fastuniq/run_{wildcards.run}
        echo "{input.r1}" > $LIST
        echo "{input.r2}" >> $LIST
        CMD="fastuniq -i $LIST -t q -o {output.r1} -p {output.r2}"
        ./tools_runner.sh "$CMD" {output.status} {output.r1} {output.r2}
        """

rule prinseqpp:
    input:
        r1=f"generated_reads/{CONFIG_PATH}/R1.{IN_FORMAT}",
        r2=f"generated_reads/{CONFIG_PATH}/R2.{IN_FORMAT}" if PAIRED else []
    output:
        r1=temp(f"results/{CONFIG_PATH}/prinseqpp/run_{{run}}/R1.{OUT_FORMAT}"),
        r2=temp(f"results/{CONFIG_PATH}/prinseqpp/run_{{run}}/R2.{OUT_FORMAT}") if PAIRED else [],
        status=f"results/{CONFIG_PATH}/prinseqpp/run_{{run}}/status.txt"
    benchmark:
        f"benchmarks/{CONFIG_PATH}/prinseqpp_{{run}}.tsv"
    resources:
        cpus_per_task=1
    shell:
        """
        GZ_FLAG=""
        if [ "{OUT_FORMAT}" = "fastq.gz" ]; then
            GZ_FLAG="-out_gz"
        fi
        if [ "{PAIRED}" = "True" ]; then
            CMD="prinseq++ -fastq {input.r1} -fastq2 {input.r2} -out_good {output.r1} -out_good2 {output.r2} -out_single /dev/null -out_single2 /dev/null -out_bad /dev/null -out_bad2 /dev/null -derep $GZ_FLAG"
            ./tools_runner.sh "$CMD" {output.status} {output.r1} {output.r2}
        else
            CMD="prinseq++ -fastq {input.r1} -out_good {output.r1} -out_bad /dev/null -derep $GZ_FLAG"
            ./tools_runner.sh "$CMD" {output.status} {output.r1}
        fi
        """

rule cdhitdup:
    input:
        r1=f"generated_reads/{CONFIG_PATH}/R1.{IN_FORMAT}",
        r2=f"generated_reads/{CONFIG_PATH}/R2.{IN_FORMAT}" if PAIRED else []
    output:
        r1=temp(f"results/{CONFIG_PATH}/cdhitdup/run_{{run}}/R1.{OUT_FORMAT}"),
        r2=temp(f"results/{CONFIG_PATH}/cdhitdup/run_{{run}}/R2.{OUT_FORMAT}") if PAIRED else [],
        status=f"results/{CONFIG_PATH}/cdhitdup/run_{{run}}/status.txt"
    benchmark:
        f"benchmarks/{CONFIG_PATH}/cdhitdup_{{run}}.tsv"
    resources:
        cpus_per_task=1
    shell:
        """
        if [ "{PAIRED}" = "True" ]; then
            CMD="cd-hit-dup -i {input.r1} -i2 {input.r2} -o {output.r1} -o2 {output.r2}"
            ./tools_runner.sh "$CMD" {output.status} {output.r1} {output.r2}
        else
            CMD="cd-hit-dup -i {input.r1} -o {output.r1}"
            ./tools_runner.sh "$CMD" {output.status} {output.r1}
        fi
        # Clean up cluster files created by cd-hit-dup
        rm -f {output.r1}.clstr {output.r2}.clstr 2>/dev/null || true
        """

rule report:
    input:
        status=expand(f"results/{CONFIG_PATH}/{{tool}}/run_{{run}}/status.txt", tool=TOOLS, run=range(1, RUNS + 1)),
        benchmarks=expand(f"benchmarks/{CONFIG_PATH}/{{tool}}_{{run}}.tsv", tool=TOOLS, run=range(1, RUNS + 1))
    output:
        f"results/{CONFIG_PATH}/report.tsv"
    params:
        tools=TOOLS,
        runs=RUNS,
        mreads=MREADS,
        paired=PAIRED_STR,
        in_out=IN_OUT_STR,
        config_path=CONFIG_PATH
    script:
        "generate_report.py"

rule plot:
    input:
        f"results/{CONFIG_PATH}/report.tsv"
    output:
        f"results/{CONFIG_PATH}/performance_plot.png"
    script:
        "plot_report.py"
