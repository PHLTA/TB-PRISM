# Regression test for a bug found in the 2026-08-27 review: an unusual
# git log format/locale (no line starting with "Date: ") crashed with a
# low-level "NA/NaN argument" error instead of falling back gracefully
# like every other failure mode here already did.
#
# Then on 2026-09-18: a real, user-visible warning ("running command
# '...' had status 128") on every Docker run, from two separate bugs -
# dir.exists(gitdir) alone doesn't mean gitdir/.git exists (gitdir itself,
# e.g. /opt/tbprism in the built image, genuinely does exist even though
# .dockerignore deliberately excludes .git from the image), and
# system(cmd, intern = TRUE) failing raises a WARNING, not an error, so
# tryCatch's error handler alone never saw it. Both fixed; the "no
# commits" test below used to paper over the second bug by wrapping the
# call itself in suppressWarnings() - now asserts no warning happens at
# all, which is the actual fix.

test_that("git_version falls back gracefully when gitdir doesn't exist", {
  result = git_version(file.path(withr::local_tempdir(), "not_a_repo"))

  expect_equal(result, c("commit unknown", "Author: unknown", "Date: unknown"))
})

test_that("git_version falls back gracefully, without warning, when gitdir exists but has no .git (e.g. the Docker image)", {
  gitdir = withr::local_tempdir()  # exists, but nothing has run `git init` here

  expect_no_warning(result <- git_version(gitdir))
  expect_equal(result, c("commit unknown", "Author: unknown", "Date: unknown"))
})

test_that("git_version falls back gracefully, without warning, on a real repo with no commits", {
  td = withr::local_tempdir()
  suppressWarnings(system(paste("git init -q", shQuote(td)), ignore.stderr = TRUE))

  expect_no_warning(result <- git_version(td))
  expect_equal(result, c("commit unknown", "Author: unknown", "Date: unknown"))
})

test_that("git_tag returns NULL, without warning, when gitdir exists but has no .git", {
  gitdir = withr::local_tempdir()

  expect_no_warning(result <- git_tag(gitdir))
  expect_null(result)
})

# 2026-12-14: reports from the Docker image always said "commit unknown",
# because .git isn't in the image. The Dockerfile now writes git_info.dcf
# from build args, and git_version()/git_tag() read it when there's no .git.

write_baked = function(dir, commit = "", author = "", date = "", tags = "") {
  writeLines(c(paste0("commit: ", commit), paste0("author: ", author),
               paste0("date: ", date), paste0("tags: ", tags)),
             file.path(dir, "git_info.dcf"))
}

test_that("git_version reads git_info.dcf when there's no .git (the Docker image)", {
  gitdir = withr::local_tempdir()
  write_baked(gitdir, commit = "abc123", author = "Jane Doe",
              date = "Sun Dec 13 13:21:26 2026 +0200", tags = "v0.1.0 v0.2.0 ")

  expect_no_warning(result <- git_version(gitdir))
  expect_equal(result, c("commit abc123", "Author: Jane Doe",
                         "Date:   Sun Dec 13 13:21:26 2026"))
  expect_equal(git_tag(gitdir), c("v0.1.0", "v0.2.0"))
})

test_that("git_version strips a negative UTC offset from the baked date too", {
  gitdir = withr::local_tempdir()
  write_baked(gitdir, commit = "abc123", author = "A", date = "Mon Jan 5 08:00:00 2026 -0500")

  expect_equal(git_version(gitdir)[3], "Date:   Mon Jan 5 08:00:00 2026")
})

test_that("an image built without the build args (empty git_info.dcf) still falls back", {
  gitdir = withr::local_tempdir()
  write_baked(gitdir)

  expect_no_warning(result <- git_version(gitdir))
  expect_equal(result, c("commit unknown", "Author: unknown", "Date: unknown"))
  expect_null(git_tag(gitdir))
})

test_that("a .git directory takes priority over git_info.dcf", {
  td = withr::local_tempdir()
  suppressWarnings(system(paste("git init -q", shQuote(td)), ignore.stderr = TRUE))
  write_baked(td, commit = "baked", author = "Baked", date = "x")

  # Repo has no commits, so `git log` fails -> fallback, not the baked info
  expect_equal(git_version(td)[1], "commit unknown")
})
