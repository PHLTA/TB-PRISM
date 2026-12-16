#' Run Kraken2 taxonomic classification for each sample in `metadata`, with a memory-mapping fallback
#'
#' Derives each sample's report file path from `report_pattern` (a filename
#' pattern containing an ID placeholder, normalized by stripping regex
#' anchors and replacing the ID-matching sub-pattern with the literal
#' string `"ID"`) and adds it to `metadata` as `report_file`. Then, for each
#' sample, runs `kraken2 --db <database> --paired [--threads N]
#' [--memory-mapping] --report <report_file> <R1_trimmed> <R2_trimmed>` via
#' [io_run_external()]. Kraken2's per-read classification stdout is
#' sent to `/dev/null` (`--output /dev/null`) since only the `--report` file
#' is needed.
#'
#' With `ram_db_path`, Kraken2 reads that RAM-staged copy of the database,
#' memory-mapped, so the copy is used in place instead of being loaded again
#' for every sample. If a run fails that way, the copy is removed (to free
#' its memory) and the same sample is retried once with the original
#' database, as are the samples after it. On a still-failing (or
#' non-memory-mapped) failure, the pipeline aborts via [log_abort()].
#'
#' @param output_dir Directory the per-sample Kraken2 report files are
#'   written into.
#' @param metadata Sample metadata data frame; must have `ID`,
#'   `R1_trimmed`, and `R2_trimmed` columns. Gains a `report_file` column.
#' @param kraken_db_path Path to the Kraken2 database directory (passed as
#'   `--db` unless `ram_db_path` is given).
#' @param report_pattern Filename pattern (as used elsewhere in the
#'   pipeline's file-matching, e.g. with a regex ID placeholder) describing
#'   where each sample's Kraken2 report should be written.
#' @param ram_db_path Path of the database's RAM-staged copy, from
#'   [io_copy_path_to_ram()], or `NULL` (default) to read `kraken_db_path`.
#' @param nc Number of cores to use, or `NULL` to resolve via
#'   [get_n_cores()]; only passed as `--threads` if more than 1.
#' @return `metadata` with the added `report_file` column.
#' @noRd
io_run_kraken2 <- function(output_dir,
                           metadata,
                           kraken_db_path,
                           report_pattern,
                           ram_db_path=NULL,
                           nc=NULL) {
  
  threads = get_n_cores(nc)
  ID_string = "\\(*\\[*[A-Za-z0-9-]+\\]*\\+*\\)+" # The string that matches the ID in the output filename pattern
  report_pattern <- 
    report_pattern |>
    stringr::str_replace(ID_string, "ID") |>
    stringr::str_replace("\\$*$", "") |>
    stringr::str_replace("^\\^*", "")
  
  if (!"report_file" %in% names(metadata))
    metadata$report_file = ""


  base_args = "--paired"
  if (length(threads) >0 && threads >1)
    base_args = c(base_args, "--threads", threads)

  for (i in seq_len(nrow(metadata))) {
    id = metadata$ID[i]
    r1 = metadata$R1_trimmed[i]
    r2 = metadata$R2_trimmed[i]
    if (!file.exists(r1) | !(file.exists(r2))) {
      if (!file.exists(r1))
        logger::log_warn(paste("No R1 trimmed file found for", id))
      if (!file.exists(r2))
        logger::log_warn(paste("No R2 trimmed file found for", id))
      next
    }
    
    report_file = file.path(output_dir,
                            stringr::str_replace(report_pattern, pattern="ID", replacement = id))
                            
    sample_args = c(base_args, "--report", shQuote(report_file), shQuote(r1), shQuote(r2))

    # kraken2's per-read classification output isn't needed (only the
    # --report file), so kraken2 writes it to /dev/null itself. It used to
    # be dropped with stdout = FALSE, but R's system2() can't capture stderr
    # without stdout: it warned "setting stdout = TRUE" and then held every
    # read's line in memory.
    run_kraken = function(db_args)
      io_run_external("kraken2", c("--output", "/dev/null", db_args, sample_args),
                      stdout = TRUE, stderr = TRUE)
    if (!is.null(ram_db_path)) {
      res = run_kraken(c("--db", shQuote(ram_db_path), "--memory-mapping"))
      if (res$status != 0) {
        logger::log_warn(paste("Kraken2 failed with the database copy in RAM;",
                               "using", kraken_db_path, "instead"))
        io_rm_from_ram(ram_db_path)
        ram_db_path = NULL
        res = run_kraken(c("--db", shQuote(kraken_db_path)))
      }
    } else {
      res = run_kraken(c("--db", shQuote(kraken_db_path)))
    }
    if (res$status != 0) {
      log_abort(step_name = "Read taxonomy", msg = paste("Command", res$cmd_str, "failed."))
    }
    metadata$report_file[i] = report_file
  }
  return(metadata)
}
