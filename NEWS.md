# tbprism (development version)

* `remove_sample` now also deletes the comparative-analysis files of samples
  that aren't in `SampleID_ALL`, and warns about such samples. It needed that
  list to find the files, so they were left behind without a message.

* Links in the comparative-analysis directories are no longer deleted when
  their target can't be read. In Docker, links to a directory that wasn't
  mounted looked broken and were removed, which left samples out of later
  comparisons. They are now kept, and reported in a warning.

* Reports now show the TB-PRISM version and the date of the last pipeline
  update, instead of a git commit, author and date that always read
  `unknown` in the Docker image. Both come from `dependencies/version.yml`,
  which a GitHub workflow rewrites on every merge to main.

* The fbiC Ala855fs deletion at 1305494 is no longer reported. It removes
  one or two units of a 62 bp repeat at the end of the gene, and the next
  unit takes their place, so the coding sequence does not change. Until now
  it was reported as a frameshift.

* The rules for calls that should not be reported now also apply to mutations
  that are already in the mutation catalog, which used to skip them. A
  rpoB 761152 T>A call below 0.3 is now dropped even if an earlier sample
  added this mutation to the local catalog, and also when the site has
  another allele.
  A sample whose only call is such a dropped one no longer stops the run.

* Kraken2 now reads the copy of its database that the run makes in
  `/dev/shm`. The copy was made but not used: Kraken2 was still given the
  original path. Each run now has its own copy, so runs that overlap on one
  machine don't remove each other's.

* A sample that was removed and is then run again from the same project
  directory is no longer left marked `removed` in
  `Sample_directory/sample_directory.tsv`.

* `remove_sample` now also deletes the dated backups of each removed
  sample's resistance report and table in `master_dir/Resistance/`; only the
  current files were deleted before.

* When a question has a fallback answer (`mtb_include_policy`,
  `comparative_analysis_include_policy`, `already_in_ca` set to `ask_user`)
  and nobody answers, the log now shows one warning saying what the run does
  instead. It used to show an error and an "--Abort" line first, as if the
  run had stopped.
* `already_in_ca` now defaults to `ask_user`: when samples being added to
  the comparative analysis are already there from an earlier run, the run
  lists them and asks whether to replace them. With no answer it replaces
  them, as before. Set `--set already_in_ca=replace` to skip the question.

* Each sample's resistance result is now also written as one flat table,
  `<ID>_resistance_table.tsv`, next to the resistance report (in the run's
  `Resistance/` and in `master_dir/Resistance/`): one row per mutation, with
  `Sample`, `Drug` and `Prediction` columns and run information on `#`
  lines at the top. The report itself is unchanged.
* Trimming and Kraken2 can be turned off: `--set quality_trim_policy=skip`
  (the later steps use the raw reads) and `--set read_taxonomy_policy=skip`
  (no Kraken2 database needed; the species is reported as not checked).
* A run with nobody to answer its questions (`docker run` without `-i`, a
  batch job) no longer stops at a question such as whether to replace a
  stored resistance result: each question has a safe default answer, which
  is logged. Only the first-run questions for `master_dir` and the Kraken2
  database still stop the run.
* `envs/tbprism-tools.yml` is one conda environment with R, every R package
  and every tool except MTBseq, pinned to the Docker image's versions, for
  installing without Docker (MTBseq stays in `envs/bioconda.yml`). MultiQC
  and Snakemake run from `PATH` when their named environments don't exist,
  and bioconda's `trimmomatic` and `snpEff` launchers are accepted.
* No more warnings at the end of a run on a new `master_dir`
  ("No such file or directory" for `Resistance` and `Taxa_summary_all`) or
  after MTBseq's expected exit status 1 ("had status 1").
  `TB_PRISM_MASTER_DIR` pointing at a missing directory now stops the run at
  once with a clear message.
* Kraken2's per-read output is written to `/dev/null` by Kraken2 itself; it
  was being read into memory and discarded.
* `docs/MANUAL.md` lists every setting with each of its options, with
  `--set` examples with and without Docker.

# tbprism 0.2.0

* A `Dockerfile` bundles every external tool dependency (MTBseq, Kraken2,
  Trimmomatic, FastQC, MultiQC, Snakemake + bwa/samtools/bcftools/freebayes/
  snpeff, R itself, and the `tbprism` package) into one image, so nothing
  needs installing separately - only real, growing data (`master_dir`,
  `project_dir`, a Kraken2 database) is supplied at runtime via mounts.
  `envs/*.yml` has the same tool set as standalone conda environment specs,
  for anyone installing directly on a host instead.
* `master_dir` and `kraken_db_path` are now prompted for interactively the
  first time they're needed (if unconfigured), and the answer is saved to
  `~/.Renviron` so future sessions pick it up automatically - a fresh
  install no longer requires finding and editing tracked YAML files before
  anything works. A non-interactive session (Docker, CI, a batch job) fails
  immediately with a message naming the relevant environment variable,
  rather than surfacing a confusing error deep inside some later step.
* The H37Rv reference genome and the WHO catalogue of resistance mutations
  now ship with the package itself (`tbprism/inst/extdata/`, ~11MB) instead
  of being something every user has to separately source and place under
  `master_dir`. `TB_PRISM_REFERENCE_DATA` overrides this, for a newer WHO
  catalogue edition or a different reference build.

# tbprism 0.1.0

Initial public release.

* End-to-end pipeline (`run_pipeline()`) for one sequencing run at a time,
  with each step skipped automatically if its output already exists from a
  previous invocation:
  - Import and register a new sequencing run, with FASTQ validation and
    sample metadata extraction.
  - FastQC / MultiQC quality control.
  - Trimmomatic quality trimming.
  - Kraken2-based read taxonomy, to flag non-MTBC samples.
  - Reference mapping and variant calling via MTBseq.
  - Addition of samples to a shared, cross-run comparative-analysis pool.
  - Tiered SNP-distance transmission cluster detection (lineage / 300 SNPs /
    3,500 SNPs / 30k SNPs / full genome) against every previously sequenced
    sample, with minimum spanning tree construction.
  - Drug resistance prediction via a Snakemake variant-calling workflow
    (bwa/samtools/bcftools/freebayes/SnpEff) plus WHO-catalogue-based
    grading, including epistasis adjustments for BDQ/CFZ (Rv0678/mmpL5) and
    AMK/KAN (eis), against a local mutation catalog that grows over time.
  - Per-sample report generation and configurable cleanup of large
    intermediate directories.
* Individually callable step functions (`step_fastqc()`, `step_resistance()`,
  etc.) for running part of the pipeline, plus `step_remove_sample()` for
  retracting a previously added sample.
* Configuration via a single set of tracked YAML files
  (`dependencies/*.yml`), with environment-variable overrides
  (`TB_PRISM_DIR`, `TB_PRISM_MASTER_DIR`, `TB_PRISM_KRAKEN_DB`,
  `TB_PRISM_CONDA_BIN`) so a fresh clone can be pointed at machine-specific
  paths without editing tracked files.
* `testthat` test suite (138 tests) and a GitHub Actions CI workflow running
  `R CMD check` on every push/PR.
