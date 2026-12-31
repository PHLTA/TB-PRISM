# GATK 3 is only installed with MTBseq (not in CI), so io_run_external() is
# mocked here. The realignment itself is tested by scripts/docker_smoke_test.sh.

test_that("io_gatk3_path returns the launcher path, ignoring other output lines", {
  used_env = NULL
  local_mocked_bindings(io_run_external = function(cmd, args, env = NULL, ...) {
    used_env <<- env
    list(status = 0, output = c("some conda message", "/envs/mtb/bin/gatk3"), cmd_str = "")
  })
  expect_equal(io_gatk3_path(env = "mtb"), "/envs/mtb/bin/gatk3")
  expect_equal(used_env, "mtb")
})

test_that("io_gatk3_path stops when the environment has no GATK 3", {
  local_mocked_bindings(io_run_external = function(...)
    list(status = 1, output = character(0), cmd_str = ""))
  expect_error(io_gatk3_path(env = "mtb"))
})

test_that("io_run_snakemake passes GATK, reference and BED file to the Snakefile", {
  withr::local_dir(withr::local_tempdir())
  src = withr::local_tempdir()
  snakefile = file.path(src, "Snakefile")
  writeLines("", snakefile)

  gatk_env = NULL
  call = NULL
  local_mocked_bindings(
    io_gatk3_path = function(env) { gatk_env <<- env; "/envs/mtb/bin/gatk3" },
    io_run_external = function(cmd, args, env = NULL, ...) {
      call <<- list(cmd = cmd, args = args, env = env)
      list(status = 0, output = character(0), cmd_str = "")
    })

  io_run_snakemake(env = "smk", snakefile = snakefile, nc = 1,
                   ref_genome = "/ref/a b.fasta", bedfile = "/ref/r.bed",
                   mtbseq_env = "mtb")

  expect_equal(gatk_env, "mtb")
  expect_equal(call$cmd, "snakemake")
  expect_equal(call$env, "smk")
  config = call$args[(which(call$args == "--config") + 1):length(call$args)]
  expect_setequal(config, shQuote(c("ref_genome=/ref/a b.fasta", "bedfile=/ref/r.bed",
                                    "gatk=/envs/mtb/bin/gatk3")))
})

test_that("the Snakefile calls variants from the realigned reads", {
  snakefile = system.file("snakefiles", "Snakefile", package = "tbprism")
  skip_if_not(nzchar(snakefile))
  lines = readLines(snakefile)
  rule = function(name) {
    start = which(lines == paste0("rule ", name, ":"))
    ends = c(grep("^(rule |#)", lines), length(lines) + 1)
    lines[start:(min(ends[ends > start]) - 1)]
  }
  expect_true(any(grepl("file = '{sample}_realigned.bam'", rule("calling"), fixed = TRUE)))
  realign = rule("indel_realignment")
  expect_true(any(grepl("bam = '{sample}_proc.bam'", realign, fixed = TRUE)))
  expect_true(any(grepl("IndelRealigner", realign, fixed = TRUE)))
  # GATK 3 fails on the newer Java that `conda run` puts in JAVA_HOME.
  expect_true(any(grepl("unset JAVA_HOME", realign, fixed = TRUE)))
})
