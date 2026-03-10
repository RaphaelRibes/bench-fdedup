1. Download the human genome reference sequence (GRCh38) from the NCBI FTP server.
2. Generate a file (or two if it's paired mode) of X millions of reads (specified with --config Mreads=X)
There will be 4 variables:
- Mreads: the number of reads to generate (default: 1 million)
- InFormat: the format of input (fastq or fastq.gz)
- OutFormat: the format of output (fastq or fastq.gz)
- Paired: whether to generate paired-end reads (default: false)

You will make a rule for each of the tools in [tools.md](tools.md).
Some support the paired-end mode, and some don't. Same for compression, specify everythin in the config file.

3. Run the generated reads through each activated rules and catch the CPU time and memory usage for each tool.
4. Generate a report comparing the performance of each tool based on the collected CPU time and memory usage data. I want also a metric on I/O performance, so you can also collect the time taken for reading and writing files for each tool.