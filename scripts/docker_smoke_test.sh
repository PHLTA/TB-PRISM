#!/usr/bin/env bash
# Smoke test for the tbprism Docker image - run inside a container built from
# it (see .github/workflows/docker-build.yaml). Confirms every bundled tool
# actually resolves and runs (not just that `docker build` exited 0 - a
# build can "succeed" while the image is still broken, as happened three
# separate times while developing this Dockerfile), then runs the same
# Quickstart demo documented in README.md end-to-end and asserts its exact,
# deterministic expected result: WHO catalogue matching itself (which this
# doesn't re-check) is already covered by the regular testthat suite in
# R CMD check - what only a real container run can catch is whether the
# whole external toolchain actually works together inside the image.
set -euo pipefail

echo "=== tool versions ==="
# || true throughout: these are purely informational (the real pass/fail
# gate is the demo pipeline run and its VCF assertions below) - several of
# these tools (bwa with no args, in particular) exit non-zero as their own
# normal way of printing version/usage info, which would otherwise trip
# `set -e` and abort the whole script despite nothing actually being wrong
# (confirmed directly: bwa's line here killed an earlier version of this
# script even though its version text printed correctly).
kraken2 --version | head -1 || true
fastqc --version || true
bwa 2>&1 | grep Version || true
samtools --version | head -1 || true
bcftools --version | head -1 || true
freebayes --version || true
snpeff -version || true
TrimmomaticPE -version || true
conda run -n bioconda MTBseq --version 2>&1 | head -3 || true
conda run -n multiqc multiqc --version || true
conda run -n snakemake snakemake --version || true

echo "=== R + tbprism ==="
Rscript -e 'library(tbprism); cat("tbprism", as.character(packageVersion("tbprism")), "loaded OK\n")'

echo "=== Quickstart demo (see README.md) ==="
WORKDIR=$(mktemp -d)
mkdir -p "$WORKDIR/resistance_catalog" "$WORKDIR/seqruns/run/GATK_Bam"
printf 'M.tuberculosis_H37Rv\t759494\t767320\trpoB_upstream;rpoB;rpoC_upstream;rpoC\nM.tuberculosis_H37Rv\t1302754\t1305501\tfbiC_upstream;fbiC\n' \
  > "$WORKDIR/resistance_catalog/resistance_mtbseqname_50upstream.bed"
cd "$WORKDIR/seqruns/run"

REF=$(Rscript -e 'cat(tbprism:::io_bundled_data_path("M._tuberculosis_H37Rv_2015-11-13.fasta"))')
# The image indexes the bundled reference at build time (see the
# Dockerfile), since the pipeline usually runs as a non-root user that
# can't write next to it. Only index it here if that's missing.
[ -f "$REF.bwt" ] || bwa index "$REF" > bwa_index.log 2>&1
for SAMPLE in DEMO001 DEMO002; do
  bwa mem -R "@RG\tID:${SAMPLE}_L1\tSM:${SAMPLE}\tPL:Illumina\tLB:L1" "$REF" \
      "${TB_PRISM_DIR}/demo_data/${SAMPLE}_L1_R1.fq.gz" "${TB_PRISM_DIR}/demo_data/${SAMPLE}_L1_R2.fq.gz" \
      2>> bwa_mem.log \
    | samtools sort -o "GATK_Bam/${SAMPLE}_L1.sorted.bam" -
  samtools rmdup "GATK_Bam/${SAMPLE}_L1.sorted.bam" "GATK_Bam/${SAMPLE}_L1.gatk.bam" 2>> bwa_mem.log
  samtools index "GATK_Bam/${SAMPLE}_L1.gatk.bam"
  mv "GATK_Bam/${SAMPLE}_L1.gatk.bam.bai" "GATK_Bam/${SAMPLE}_L1.gatk.bai"
  rm "GATK_Bam/${SAMPLE}_L1.sorted.bam"
done

Rscript -e '
ref_genome = tbprism:::io_bundled_data_path("M._tuberculosis_H37Rv_2015-11-13.fasta")
tbprism:::io_run_snakemake(
  env = "snakemake",
  snakefile = file.path(Sys.getenv("TB_PRISM_DIR"), "snakefiles", "Snakefile"),
  nc = 2,
  ref_genome = normalizePath(ref_genome),
  bedfile = normalizePath("../../resistance_catalog/resistance_mtbseqname_50upstream.bed")
)
'

OUT="$WORKDIR/seqruns/run/res_region_variants/DEMO001_L1.vcf"
VARIANT_COUNT=$(grep -vc "^#" "$OUT")
if [ "$VARIANT_COUNT" -ne 1 ]; then
  echo "FAIL: expected exactly 1 variant, found $VARIANT_COUNT" >&2
  exit 1
fi
VARIANT_LINE=$(grep -v "^#" "$OUT")
echo "$VARIANT_LINE" | grep -q $'\t761154\t' || { echo "FAIL: wrong position" >&2; exit 1; }
echo "$VARIANT_LINE" | grep -q $'\tTCG\tCTT\t' || { echo "FAIL: wrong REF/ALT" >&2; exit 1; }
echo "$VARIANT_LINE" | grep -q "p.Ser450Leu" || { echo "FAIL: missing expected SnpEff annotation" >&2; exit 1; }

# DEMO002 carries one 62 bp deletion at the end of fbiC. Without the
# indel_realignment rule it is called as a SNP (1305593 C>G) instead.
OUT="$WORKDIR/seqruns/run/res_region_variants/DEMO002_L1.vcf"
CALLS=$(grep -v "^#" "$OUT" | awk '{print $2, length($4), $5}')
if [ "$CALLS" != "1305494 63 C" ]; then
  echo "FAIL: expected only the 62 bp fbiC deletion (1305494 63 C), found: $CALLS" >&2
  exit 1
fi

# The realignment's temporary files must not be left in the project directory.
LEFTOVER=$(find . -maxdepth 2 \( -name '*_realign*' -o -name '*_proc.bam*' -o -path './realign_reference/*' \) -not -path './snakemake_logs*')
[ -z "$LEFTOVER" ] || { echo "FAIL: temporary files left behind: $LEFTOVER" >&2; exit 1; }

echo "=== ALL SMOKE TESTS PASSED (rpoB p.Ser450Leu, 761154 TCG>CTT, and the 62 bp fbiC deletion at 1305494, correctly called) ==="
