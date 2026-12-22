# Report headers used to show "commit unknown / Author: unknown / Date:
# unknown" in the Docker image, which has no .git. They now show the version
# and last-update date from dependencies/version.yml instead.

test_that("pipeline_version reads version and date from dependencies/version.yml", {
  td = withr::local_tempdir()
  dir.create(file.path(td, "dependencies"))
  writeLines(c('version: "1.2.3"', 'date: "2026-12-17"'),
             file.path(td, "dependencies", "version.yml"))

  expect_equal(pipeline_version(td),
               c("TB-PRISM", "Version: 1.2.3", "Last update: 2026-12-17"))
})

test_that("pipeline_version says unknown, without warning, when version.yml is missing", {
  expect_no_warning(result <- pipeline_version(withr::local_tempdir()))
  expect_equal(result, c("TB-PRISM", "Version: unknown", "Last update: unknown"))
})

test_that("run_info no longer reports commit or author", {
  td = withr::local_tempdir()
  dir.create(file.path(td, "dependencies"))
  writeLines(c('version: "1.2.3"', 'date: "2026-12-17"'),
             file.path(td, "dependencies", "version.yml"))

  expect_false(any(grepl("commit|Author", run_info(td))))
})

test_that("the repo's version.yml matches tbprism/DESCRIPTION", {
  repo = normalizePath(test_path("..", "..", ".."), mustWork = FALSE)
  vfile = file.path(repo, "dependencies", "version.yml")
  skip_if_not(file.exists(vfile))

  v = yaml::read_yaml(vfile)
  desc = read.dcf(file.path(repo, "tbprism", "DESCRIPTION"), fields = "Version")[1, 1]
  expect_equal(v$version, unname(desc))
  expect_match(v$date, "^[0-9]{4}-[0-9]{2}-[0-9]{2}$")
})
