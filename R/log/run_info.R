run_info = function(pipeline_dir, 
                    session = FALSE, 
                    runtime = FALSE) {
  
  info = pipeline_version(pipeline_dir)
  if (runtime)
    info = c(info, format(Sys.time(), "%Y-%m-%d %H:%M:%S"))
  if (session) {
    sinfo = session_info()
    info = paste(c(info, sinfo, ""), collapse = "\n")
  }
  return(info)
}

#' TB-PRISM version and last-update date, for report headers
#'
#' Read from `dependencies/version.yml`, which the version-stamp GitHub
#' workflow rewrites on every push to main (version from
#' tbprism/DESCRIPTION, date of that push). Reading a file rather than
#' asking git means the Docker image, which has no `.git`, reports the same.
#'
#' @param pipeline_dir Path to the TB-PRISM repository.
#' @return `c("TB-PRISM", "Version: <x.y.z>", "Last update: <YYYY-MM-DD>")`,
#'   with `"unknown"` for whatever can't be found.
#' @noRd
pipeline_version = function(pipeline_dir) {
  vfile = file.path(pipeline_dir, "dependencies", "version.yml")
  v = if (file.exists(vfile))
    tryCatch(yaml::read_yaml(vfile), error = function(e) list())
  else list()
  field = function(x)
    if (length(x) == 1 && !is.na(x) && nzchar(x)) as.character(x) else "unknown"
  c("TB-PRISM", paste("Version:", field(v$version)),
    paste("Last update:", field(v$date)))
}

session_info = function() {
  si = capture.output(sessionInfo())
  si = gsub("^ +", "", si)
  si = gsub("^\\[[0-9]+\\]", "", si)
  si = gsub("^ *", "", si)
  si = gsub(" +$", "", si)
  return(si)
}
