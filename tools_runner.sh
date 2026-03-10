#!/bin/bash
# Restrict virtual memory to 32GB (33,554,432 KB)
ulimit -v 33554432

# Disable exiting on error
set +e

COMMAND="$1"
OOM_FLAG="$2"
shift 2

# run the command
eval "$COMMAND"
EXIT_CODE=$?

if [ $EXIT_CODE -ne 0 ]; then
  # exit code 137 typically means OOM kill by out of memory, or other fatal errors
  echo "OOM_OR_FAIL: $EXIT_CODE" > "$OOM_FLAG"
  echo "Command failed with exit code $EXIT_CODE"
  # Create dummy output files so snakemake doesn't fail
  for file in "$@"; do
    mkdir -p "$(dirname "$file")"
    touch "$file"
  done
else
  echo "SUCCESS" > "$OOM_FLAG"
fi
exit 0
