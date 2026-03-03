#!/bin/bash
# scripts/lib_metrics.sh

# Fonction pour extraire les métriques et écrire le CSV
# Args: $1=TIME_LOG, $2=METRIC_CSV, $3=TOOL_NAME, $4=SIZE_GB, $5=SCENARIO, $6=STATUS
write_metrics() {
    local time_log=$1
    local csv_out=$2
    local tool=$3
    local size=$4
    local scenario=$5
    local status=$6

    local max_ram_kb="0"
    local time_sec="0"

    if [ -f "$time_log" ]; then
        # Extraction mémoire (Maximum resident set size en kB)
        max_ram_kb=$(grep "Maximum resident set size" "$time_log" | awk '{print $NF}')
        # Extraction temps (Elapsed (wall clock) time)
        time_sec=$(grep "Elapsed (wall clock) time" "$time_log" | awk '{print $NF}')
    fi

    # Conversion GB et Check Limite 50GB (51200000 kB)
    local limit_kb=51200000
    local ram_gb="NaN"

    if [ "$status" == "SUCCESS" ] && [ -n "$max_ram_kb" ] && [ "$max_ram_kb" -gt 0 ]; then
        ram_gb=$(echo "scale=2; $max_ram_kb / 1048576" | bc)

        # Si dépassement logiciel (même si Slurm n'a pas tué)
        if [ "$max_ram_kb" -gt "$limit_kb" ]; then
            ram_gb="NaN"
            status="OOM_SOFT_LIMIT"
        fi
    else
        ram_gb="NaN"
    fi

    # Écriture CSV
    echo "tool,size_gb,scenario,ram_gb,status,time_sec" > "$csv_out"
    echo "${tool},${size},${scenario},${ram_gb},${status},${time_sec}" >> "$csv_out"
}