#' Remove a RAM-staged copy made by [io_copy_path_to_ram()]
#'
#' A no-op (with no warning) if the copy is already gone.
#'
#' @param ram_path Path of the copy, as returned by [io_copy_path_to_ram()]
#'   (not the path of the original).
#' @return `NULL`, invisibly. Called for its side effect of removing the
#'   RAM-staged copy.
#' @noRd
io_rm_from_ram <- function(ram_path) {
  if (dir.exists(ram_path)) {
    logger::log_info(paste("Removing", ram_path))
    unlink(ram_path, recursive = TRUE)
  }
  invisible(NULL)
}
