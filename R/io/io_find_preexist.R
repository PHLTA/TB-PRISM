# Getting a name of a directory, an expected pattern of file names and a list of
# sample IDs. Checking for which IDs there is already an extisting file
# name matching the pattern inside the directory.
# Returning the IDs that already have a file.
#' Find, per sample ID, which existing files in `dir` match its expected filename pattern
#'
#' For each sample ID, lists the files already present in `dir` whose
#' basename matches `filename_pattern` and contains that ID, so callers can
#' skip re-generating outputs a previous run already produced. Aborts (via
#' [log_abort()]) if any matched file is claimed by more than one sample ID,
#' since that indicates an ambiguous/non-unique filename pattern.
#'
#' @param dir Directory to search for existing output files.
#' @param sampleids Character vector of sample IDs to check.
#' @param filename_pattern One or more regex patterns (passed to
#'   [list.files()]) that candidate filenames must match; a file is
#'   included if it matches *any* of them. Matched separately per pattern
#'   (rather than passing the whole vector to a single [list.files()]
#'   call, which silently uses only its first element - some callers
#'   combine several config entries, some themselves multi-pattern, into
#'   one `filename_pattern` vector, e.g. `step_delete_temp_dirs.R`
#'   combining `trimmomatic`/`trimmomatic_nolibnum`/`trimmomatic_no_pair`).
#' @param step_name Name of the calling pipeline step, used to label any
#'   abort message.
#' @param check_exist If `TRUE` (default), leave out symlinks whose target
#'   can't be read (with a warning; they are not deleted) and resolve the
#'   surviving paths via [check_if_exists()].
#' @param true_path Passed through to [check_if_exists()]; if `TRUE`,
#'   surviving paths are normalized with [normalizePath()].
#' @return A named list, one element per sample ID in `sampleids`, each
#'   holding the (possibly empty) character vector of matching file paths
#'   for that ID.
#' @noRd
io_find_preexist <- function(dir, sampleids, filename_pattern, step_name,
                             check_exist = TRUE, true_path = TRUE) {
  l = lapply(unlist(filename_pattern), function(fp)
    list.files(dir, pattern = fp, full.names = T))
  l = unlist(l)
  preexist = lapply(sampleids, function(id) l[filename_has_id(basename(l), id)])
  names(preexist) = sampleids
  ul = unlist(preexist)
  if (sum(duplicated(ul))>0)
    log_abort(step_name = step_name,
              paste(paste(ul[duplicated(ul)], collapse = "\n"), "match more than one ID."))

  if (check_exist) {
    # Checked once for all samples, so there is one warning, not one per sample
    readable = check_if_exists(unique(ul), true_path = FALSE)
    preexist = lapply(preexist, function(f) {
      f = f[f %in% readable]
      if (length(f) > 0 && true_path) normalizePath(f) else f
    })
  }
  return(preexist)
}

# Does each file name start with the sample ID, as a whole token? The ID has
# to be followed by the end of the name or a character that cannot be part of
# another ID (not a letter, digit or "-"). Matching the ID as an unanchored
# regex, as this used to, made "40-19_S6" also claim the files of
# "240-19_S6", and "ERR1" those of "ERR10" and "ERR1-b".
#' @noRd
filename_has_id <- function(filenames, id) {
  if (length(filenames) == 0) return(logical(0))
  n = nchar(id)
  next_char = substr(filenames, n + 1, n + 1)
  startsWith(filenames, id) & !grepl("[A-Za-z0-9-]", next_char)
}

#' Get the sample IDs that already have exactly `n` matching pre-existing files
#'
#' Wraps [io_find_preexist()] and filters down to the IDs whose matched-file
#' count equals `n`, i.e. the IDs that should be treated as "already done"
#' for a step that expects exactly `n` output file(s) per sample.
#'
#' @param dir Directory to search for existing output files.
#' @param sampleids Character vector of sample IDs to check.
#' @param filename_pattern One or more regex patterns that candidate
#'   filenames must match (see [io_find_preexist()]).
#' @param n Expected number of matching files per sample ID to count as
#'   pre-existing/complete (default `1`).
#' @param step_name Name of the calling pipeline step, used to label any
#'   abort message from [io_find_preexist()].
#' @return Character vector of sample IDs that have exactly `n` matching
#'   files.
#' @noRd
io_check_preexist <- function(dir, sampleids, filename_pattern, n=1, step_name) {
  preexist = io_find_preexist(dir, sampleids, filename_pattern, step_name)
  return(names(which(sapply(preexist, length) ==n)))
}

#' Drop paths that can't be read, without deleting anything
#'
#' A symlink whose target isn't visible is not necessarily stale: in Docker,
#' every link to a directory that wasn't mounted looks broken. Such links are
#' left on disk, dropped from the returned vector so they aren't used as
#' files, and reported in a warning.
#'
#' @param filenames Character vector of candidate file paths.
#' @param true_path If `TRUE` (default), normalize the surviving paths with
#'   [normalizePath()].
#' @return Character vector of the paths that exist on disk, normalized if
#'   `true_path` is `TRUE`.
#' @noRd
check_if_exists = function(filenames, true_path = TRUE) {
  if (length(filenames) == 0) return(filenames)
  unreadable = !file.exists(filenames)
  if (any(unreadable)) {
    bad = filenames[unreadable]
    logger::log_warn(paste0(
      length(bad), " file(s) in ", paste(unique(dirname(bad)), collapse = ", "),
      " can't be read, and are treated as missing (nothing was deleted). ",
      "If they are symbolic links, their targets were moved or deleted or, ",
      "in Docker, are in a directory that is not mounted. First one: ",
      bad[1], " -> ", Sys.readlink(bad[1])))
    filenames = filenames[!unreadable]
  }
  if (length(filenames) > 0 && true_path)
    filenames = normalizePath(filenames)
  return(filenames)
}
