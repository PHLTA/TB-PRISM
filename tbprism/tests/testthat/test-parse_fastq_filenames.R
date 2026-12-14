patterns = list(
  short = "^([A-Za-z0-9]+)_([A-Za-z0-9]+)_(R[12])\\.(fq|fastq)(\\.gz)?$",
  nolibnum = "^([A-Za-z0-9]+)_(R[12])\\.(fq|fastq)(\\.gz)?$",
  sra = "^([A-Za-z0-9]+)_([12])\\.(fq|fastq)(\\.gz)?$"
)

test_that("parse_fastq_filenames extracts ID, LibNumber, and Read for real filename shapes", {
  result = parse_fastq_filenames(c("S1_L1_R1.fq.gz", "S1_L1_R2.fq.gz"), patterns)

  expect_equal(result$ID, c("S1", "S1"))
  expect_equal(result$LibNumber, c("L1", "L1"))
  expect_equal(result$Read, c("1", "2"))
})

test_that("parse_fastq_filenames leaves LibNumber empty for a pattern with no lib field", {
  result = parse_fastq_filenames(c("S1_R1.fq.gz", "S1_R2.fq.gz"), patterns)

  expect_equal(result$LibNumber, c("", ""))
})

test_that("lib-number detection doesn't depend on the ID and lib regex text matching", {
  # Regression test: the ID and lib capture groups used to be distinguished
  # from a "no lib field" pattern by comparing their regex TEXT for
  # equality, which broke silently the moment either group's character
  # class diverged from the other's.
  divergent_patterns = list(
    short = "^([A-Za-z0-9-]+)_([A-Za-z0-9]+)_(R[12])\\.(fq|fastq)(\\.gz)?$"
  )

  result = parse_fastq_filenames(c("S1_L1_R1.fq.gz", "S1_L1_R2.fq.gz"), divergent_patterns)

  expect_equal(result$LibNumber, c("L1", "L1"))
})

test_that("get_sample_info maps R1/R2 paths by read number, not input order", {
  # Regression test: pivot_wider() orders columns by first appearance, and
  # the columns were then renamed positionally, so input listing R2 before
  # R1 swapped R1_original_path and R2_original_path.
  files = c("/raw/S1_L1_R2.fq.gz", "/raw/S1_L1_R1.fq.gz",
            "/raw/S2_L2_R1.fq.gz", "/raw/S2_L2_R2.fq.gz")
  result = get_sample_info(files, patterns)

  expect_equal(names(result), c("ID", "LibNumber", "R1_original_path", "R2_original_path"))
  expect_equal(result$R1_original_path, c("/raw/S1_L1_R1.fq.gz", "/raw/S2_L2_R1.fq.gz"))
  expect_equal(result$R2_original_path, c("/raw/S1_L1_R2.fq.gz", "/raw/S2_L2_R2.fq.gz"))
})
