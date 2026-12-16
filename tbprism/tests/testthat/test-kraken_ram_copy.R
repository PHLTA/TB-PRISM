# The Kraken2 database was copied to /dev/shm, but kraken2 was still given the
# original path, so the copy took up memory (110 GB) without being read. Found
# with a memory benchmark of the pipeline on 2026-12-16.

fake_db = function(env = parent.frame()) {
  db = file.path(withr::local_tempdir(.local_envir = env), "krakenDB")
  dir.create(db)
  writeLines("hash", file.path(db, "hash.k2d"))
  db
}

fake_metadata = function(dir, ids) {
  md = data.frame(ID = ids,
                  R1_trimmed = file.path(dir, paste0(ids, "_1.fq")),
                  R2_trimmed = file.path(dir, paste0(ids, "_2.fq")))
  file.create(md$R1_trimmed, md$R2_trimmed)
  md
}

# Replaces io_run_external(); records each kraken2 command's arguments.
record_kraken = function(status, env = parent.frame()) {
  calls = list()
  testthat::local_mocked_bindings(
    io_run_external = function(cmd, args, ...) {
      calls[[length(calls) + 1]] <<- args
      list(status = status(args), cmd_str = cmd)
    }, .env = env)
  function() calls
}
db_of = function(args) args[which(args == "--db") + 1]

run_fake = function(md, dir, db, ram)
  io_run_kraken2(output_dir = dir, metadata = md, kraken_db_path = db,
                 report_pattern = "^([A-Za-z0-9-]+)_report.tsv$", ram_db_path = ram, nc = 1)

test_that("io_copy_path_to_ram returns a separate, complete copy each time", {
  db = fake_db()
  shm = withr::local_tempdir()
  a = io_copy_path_to_ram(db, shm)
  b = io_copy_path_to_ram(db, shm)
  expect_false(a == b)
  io_rm_from_ram(a)
  expect_false(dir.exists(a))
  expect_equal(readLines(file.path(b, "hash.k2d")), "hash")
  expect_true(file.exists(file.path(db, "hash.k2d")))
})

test_that("io_copy_path_to_ram copies the files of a symlinked database", {
  db = fake_db()
  link = file.path(dirname(db), "link")
  file.symlink(db, link)
  copy = io_copy_path_to_ram(link, withr::local_tempdir())
  expect_equal(readLines(file.path(copy, "hash.k2d")), "hash")
  expect_equal(unname(Sys.readlink(file.path(copy, "hash.k2d"))), "")
})

test_that("io_copy_path_to_ram returns NULL when there is no room", {
  local_mocked_bindings(ram_enough = function(...) FALSE)
  shm = withr::local_tempdir()
  expect_null(io_copy_path_to_ram(fake_db(), shm))
  expect_length(list.files(shm), 0)
})

test_that("kraken2 reads the RAM copy, memory-mapped, for every sample", {
  dir = withr::local_tempdir()
  calls = record_kraken(function(args) 0)
  run_fake(fake_metadata(dir, c("S1", "S2")), dir, "/disk/db", "/ram/db")
  expect_length(calls(), 2)
  for (args in calls()) {
    expect_equal(db_of(args), shQuote("/ram/db"))
    expect_true("--memory-mapping" %in% args)
  }
})

test_that("without a RAM copy, kraken2 reads the original database", {
  dir = withr::local_tempdir()
  calls = record_kraken(function(args) 0)
  run_fake(fake_metadata(dir, "S1"), dir, "/disk/db", NULL)
  expect_equal(db_of(calls()[[1]]), shQuote("/disk/db"))
  expect_false("--memory-mapping" %in% calls()[[1]])
})

test_that("if kraken2 fails with the RAM copy, it is removed and the original is used", {
  dir = withr::local_tempdir()
  ram = fake_db()
  calls = record_kraken(function(args) as.integer("--memory-mapping" %in% args))
  run_fake(fake_metadata(dir, c("S1", "S2")), dir, "/disk/db", ram)
  expect_equal(vapply(calls(), db_of, ""), shQuote(c(ram, "/disk/db", "/disk/db")))
  expect_false(dir.exists(ram))
})
