#' Copy a directory into `/dev/shm` (RAM-backed tmpfs) if there's room
#'
#' Used to stage large, repeatedly-read inputs (e.g. the Kraken2 database) in
#' RAM for faster access. Checks the actual available space at `shm_dir`
#' itself via [ram_enough()] first and skips the copy (returning `NULL`)
#' rather than risking an out-of-space condition; also returns `NULL` if
#' the underlying `cp` command fails, after removing the partial copy.
#'
#' Each call makes its own copy, in a new directory. Runs that overlap on
#' one machine share `/dev/shm`, so with a fixed name one run would overwrite
#' or remove the copy another run is reading.
#'
#' @param path Path to the directory to copy.
#' @param shm_dir RAM-backed directory to copy into (default `/dev/shm`).
#' @return The path of the copy, to be read instead of `path` and later
#'   removed with [io_rm_from_ram()]; `NULL` if the copy was skipped (not
#'   enough room) or failed.
#' @noRd
io_copy_path_to_ram <- function(path, shm_dir = "/dev/shm") {
  if (!ram_enough(path, destination = shm_dir)) {
    logger::log_warn(paste("Not enough room at", shm_dir, "to copy", path, "- skipping"))
    return(NULL)
  }

  ram_path = tempfile(paste0("tbprism_", basename(path), "_"), tmpdir = shm_dir)
  dir.create(ram_path)
  logger::log_info(paste("Copying", path, "to", ram_path))
  # "/." and -L copy the files themselves, also when the directory or a file
  # in it is a symlink: a copied link would still be read from disk.
  x = system(paste("cp -rL", shQuote(file.path(path, ".")), shQuote(ram_path)))
  if (x != 0) {
    logger::log_warn(paste("Failed to copy", path, "to", ram_path, "(cp exited", x, ")"))
    io_rm_from_ram(ram_path)
    return(NULL)
  }
  return(ram_path)
}
