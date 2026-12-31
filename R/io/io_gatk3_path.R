#' Locate the GATK 3 launcher in MTBseq's conda environment
#'
#' `snakefiles/Snakefile`'s `indel_realignment` rule needs GATK 3
#' (`RealignerTargetCreator`/`IndelRealigner` were removed in GATK 4). It is
#' already installed as a dependency of MTBseq, but in MTBseq's environment,
#' while the Snakefile's `shell:` blocks run with the PATH `snakemake` was
#' started with. The launcher finds its own jar and Java from its real
#' location, so its absolute path is enough to run it from outside.
#'
#' Depending on the build, bioconda names the launcher `gatk3` or `gatk`.
#' `gatk3` is tried first, since `gatk` can also be GATK 4.
#'
#' @param env Name of the conda environment MTBseq is installed in (default
#'   `"bioconda"`).
#' @return Absolute path to the launcher. Errors (via [log_abort()]) if there
#'   is none: calling without realignment would silently give different
#'   variants.
#' @noRd
io_gatk3_path = function(env = "bioconda") {
  res = io_run_external("bash",
                        c("-c", shQuote("command -v gatk3 || command -v gatk")),
                        env = env, verbose = FALSE)
  # Only a line that is a path: `conda run` can add messages of its own.
  path = grep("^/", trimws(res$output), value = TRUE)
  if (res$status != 0 || length(path) == 0)
    log_abort(step_name = "Resistance",
              msg = paste0("Could not find GATK 3 (gatk3 or gatk) in the conda environment '",
                           env, "'. It is needed to realign reads around indels before ",
                           "calling variants, and is installed together with MTBseq."))
  path[1]
}
