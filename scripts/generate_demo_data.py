#!/usr/bin/env python3
"""Regenerate demo_data/DEMO00{1,2}_L1_R{1,2}.fq.gz - tiny, synthetic paired-end
read sets for validating a TB-PRISM install's resistance-calling toolchain
(bwa/samtools/freebayes/bcftools/snpeff/snakemake), without needing real WGS
data or a Kraken2 database.

DEMO001 simulates ~40x coverage over an 8kb window of the bundled H37Rv reference
around rpoB (chr:758000-766000, comfortably covering the gene plus flanking
region), with one deliberately injected mutation: rpoB p.Ser450Leu
(NC_000962.3:761154 TCG>CTT), the WHO catalogue's grade-1 ("Assoc w R")
rifampicin-resistance variant (WHO_catalogue_2nd_edition.tab, variant
"rpoB_p.Ser450Leu"). No other mutations are introduced (wgsim -r 0) so the
expected result is fully deterministic: exactly one variant, at exactly that
position, that should be detected as conferring rifampicin resistance.

DEMO002 is the same, over 1302000-1309000 around fbiC, with one 62 bp deletion
(NC_000962.3:1305494, fbiC p.Ala855fs, in a repeat at the end of the gene). It
checks the Snakefile's indel_realignment rule: without realignment, freebayes
reports this deletion as a SNP, 1305593 C>G. Its reads are 250 bp: GATK
only realigns to an indel that bwa already found in at least
one read, and with 150 bp reads bwa never finds this one.

Requires wgsim (ships with samtools/htslib) and gzip on PATH. Run from the
repo root:

    python3 scripts/generate_demo_data.py

See README.md's Quickstart section for how to use the generated files.
"""
import gzip
import shutil
import subprocess
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
REF_FASTA = REPO_ROOT / "reference_data" / "M._tuberculosis_H37Rv_2015-11-13.fasta"
OUT_DIR = REPO_ROOT / "demo_data"

# Positions and windows are 1-based, inclusive.
# n_pairs: ~40x coverage of the window.
SAMPLES = [
    # rpoB p.Ser450Leu
    {"name": "DEMO001_L1", "contig": "rpoB_window_S450L_mutated", "pos": 761154, "ref": "TCG", "alt": "CTT",
     "window": (758000, 766000), "n_pairs": 1100},
    # fbiC p.Ala855fs, a 62 bp deletion
    {"name": "DEMO002_L1", "contig": "fbiC_window_del62_mutated", "pos": 1305494,
     "ref": "CGGCCTAGCCCCGGCGACGATGCCGGGTCGCGGGATGCGGCCCGTTGAGGAGCGGGGCAATCT",
     "alt": "C", "window": (1302000, 1309000), "n_pairs": 560, "read_len": 250},
]


def read_fasta(path):
    header, seq_lines = None, []
    with open(path) as f:
        for line in f:
            if line.startswith(">"):
                header = line.strip()
            else:
                seq_lines.append(line.strip())
    return header, "".join(seq_lines)


def write_fasta(path, header, seq, width=70):
    with open(path, "w") as f:
        f.write(header + "\n")
        for i in range(0, len(seq), width):
            f.write(seq[i:i + width] + "\n")


def make_sample(genome, name, contig, pos, ref, alt, window, n_pairs, read_len=150):
    zero_based = pos - 1
    actual_ref = genome[zero_based:zero_based + len(ref)]
    if actual_ref.upper() != ref:
        sys.exit(f"Reference mismatch at {pos}: expected {ref}, found {actual_ref}")

    start, end = window
    window_seq = genome[start - 1:end]
    mut_offset = zero_based - (start - 1)
    mutated_window = window_seq[:mut_offset] + alt + window_seq[mut_offset + len(ref):]

    tmp_fasta = OUT_DIR / f"_tmp_{name}_mutated.fasta"
    write_fasta(tmp_fasta, f">{contig}", mutated_window)

    tmp_r1, tmp_r2 = OUT_DIR / "_tmp_R1.fq", OUT_DIR / "_tmp_R2.fq"
    # -r 0: no additional random mutations - the injected one above is the
    # only variant this dataset should ever produce.
    # -e 0.005: a modest, realistic sequencing error rate.
    # -S 42: fixed seed, so this script is reproducible.
    subprocess.run(
        ["wgsim", "-N", str(n_pairs), "-1", str(read_len), "-2", str(read_len), "-r", "0",
         "-e", "0.005", "-S", "42", str(tmp_fasta), str(tmp_r1), str(tmp_r2)],
        check=True)

    for tmp, read in [(tmp_r1, "R1"), (tmp_r2, "R2")]:
        final = OUT_DIR / f"{name}_{read}.fq.gz"
        # mtime=0: the same reads always give the same file.
        with open(tmp, "rb") as src, open(final, "wb") as raw, \
                gzip.GzipFile("", "wb", fileobj=raw, mtime=0) as dst:
            shutil.copyfileobj(src, dst)
        print(f"Wrote {final}")

    for tmp in [tmp_fasta, tmp_r1, tmp_r2]:
        tmp.unlink()


def main():
    if shutil.which("wgsim") is None:
        sys.exit("wgsim not found on PATH (ships with samtools/htslib)")

    _, genome = read_fasta(REF_FASTA)
    OUT_DIR.mkdir(exist_ok=True)
    # Sample names on the command line regenerate only those samples.
    wanted = sys.argv[1:] or [s["name"] for s in SAMPLES]
    unknown = set(wanted) - {s["name"] for s in SAMPLES}
    if unknown:
        sys.exit(f"Unknown sample(s): {', '.join(sorted(unknown))}")
    for sample in SAMPLES:
        if sample["name"] in wanted:
            make_sample(genome, **sample)


if __name__ == "__main__":
    main()
