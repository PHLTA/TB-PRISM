#' Get the latest git commit/author/date line from a repository, for provenance reporting
#'
#' Runs `git log` against `gitdir` and extracts the commit, author, and date
#' lines from the first (most recent) log entry, stripping the author's
#' email address and the date's UTC offset. Used to stamp reports with which
#' TB-PRISM version produced them. Falls back to `"commit unknown"` /
#' `"Author: unknown"` / `"Date: unknown"` if `gitdir` isn't a directory, the
#' `git log` command fails, or its output doesn't have the expected shape
#' (e.g. no line starting with `"Date: "`, which could happen with an
#' unusual git log format/locale/pretty-format) - the whole parse is wrapped
#' in one `tryCatch` so any of those failure modes degrades gracefully
#' instead of raising an error.
#'
#' Without a `.git` (the Docker image, whose `.dockerignore` excludes it),
#' the commit/author/date are read instead from `gitdir/git_info.dcf`,
#' written at image build time (see [read_baked_git_info()]).
#'
#' @param gitdir Path to the repository's working directory (its `.git`
#'   subdirectory is used as `--git-dir`).
#' @return Character vector of the commit/author/date lines from the latest
#'   git log entry, or the fallback vector described above on failure.
#' @noRd
git_version = function(gitdir) {
  fallback = c("commit unknown", "Author: unknown", "Date: unknown")
  # dir.exists(gitdir) alone isn't enough: gitdir itself (e.g. /opt/tbprism
  # in the Docker image) genuinely exists even though .dockerignore
  # excludes .git from the image - checking for .git specifically avoids
  # ever running `git` there at all, rather than running it and having it
  # fail (confirmed directly: this is exactly what produced a real,
  # user-visible "running command '...' had status 128" warning on every
  # Docker run).
  if (!dir.exists(file.path(gitdir, ".git"))) {
    baked = read_baked_git_info(gitdir)
    if (is.null(baked) || baked[["commit"]] == "") return(fallback)
    return(c(paste("commit", baked[["commit"]]),
             paste("Author:", baked[["author"]]),
             # Same shape as `git log`'s own Date line, offset stripped as below
             paste0("Date:   ", sub(" [+-][0-9]{4}$", "", baked[["date"]]))))
  }

  cmd = paste0("git --git-dir=", shQuote(paste0(gitdir, "/.git")), " log")
  # Wrapping the whole parse, not just the system() call, in one tryCatch:
  # an unusual git log format/locale/pretty-format (no line starting with
  # "Date: ") would otherwise throw a low-level "NA/NaN argument" error
  # from 1:NA below instead of falling back gracefully like every other
  # failure mode here already does. suppressWarnings(), not just
  # tryCatch(): system(cmd, intern = TRUE) failing (e.g. a corrupted repo,
  # even with .git present) raises a WARNING, not an error - tryCatch's
  # error handler alone never sees it, so it would otherwise leak straight
  # through to the caller even though the function still falls back
  # correctly either way.
  tryCatch({
    x = suppressWarnings(system(cmd, intern = T))
    if (length(x) == 0) stop("empty git log output")
    date_line = grep("^Date: ", x)[1]
    if (is.na(date_line)) stop("no 'Date: ' line found in git log output")
    x = x[1:date_line]
    x = gsub(" +<.*@.*>", "", x)
    x[length(x)] = gsub(" \\+[0-9]+$", "", x[length(x)])
    x
  }, error = function(e) fallback)
}

#' Get the list of git tags in a repository
#'
#' @param gitdir Path to the repository's working directory (its `.git`
#'   subdirectory is used as `--git-dir`).
#' @return Character vector of tag names, or `NULL` if the `git tag` command
#'   fails.
#' @noRd
git_tag = function(gitdir) {
  # See git_version()'s own comment on both of these: gitdir itself can
  # exist without a .git inside it (e.g. the Docker image, which
  # .dockerignore deliberately excludes .git from), and system() failing
  # raises a warning rather than an error, so tryCatch's error handler
  # alone wouldn't catch it.
  if (!dir.exists(file.path(gitdir, ".git"))) {
    baked = read_baked_git_info(gitdir)
    if (is.null(baked)) return(NULL)
    tags = strsplit(trimws(baked[["tags"]]), "\\s+")[[1]]
    if (length(tags) == 0) return(NULL)
    return(tags)
  }
  cmd = paste0("git --git-dir=", shQuote(paste0(gitdir, "/.git")), " tag")
  tag = tryCatch(suppressWarnings(system(cmd, intern = T)),
                 error = function(e) NULL)
  return(tag)
}

#' Read the git info baked into the Docker image at build time
#'
#' The Dockerfile writes `git_info.dcf` (fields `commit`, `author`, `date`,
#' `tags`) into the pipeline directory from build args, which
#' `scripts/docker_build.sh` and the docker-build CI workflow fill in from
#' the checkout. A plain `docker build .` leaves the fields empty.
#'
#' @param gitdir The pipeline directory (e.g. `/opt/tbprism` in the image).
#' @return A named character vector with all four fields (missing ones as
#'   `""`), or `NULL` if the file doesn't exist or can't be read.
#' @noRd
read_baked_git_info = function(gitdir) {
  infofile = file.path(gitdir, "git_info.dcf")
  if (!file.exists(infofile)) return(NULL)
  info = tryCatch(suppressWarnings(read.dcf(infofile, all = TRUE)),
                  error = function(e) NULL)
  if (is.null(info) || nrow(info) == 0) return(NULL)
  fields = c("commit", "author", "date", "tags")
  out = vapply(fields, function(f) {
    v = if (f %in% names(info)) as.character(info[[f]][1]) else ""
    if (is.na(v)) "" else trimws(v)
  }, character(1))
  out
}

