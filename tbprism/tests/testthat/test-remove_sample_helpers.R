test_that("count_rows_to_remove counts matching rows", {
  td = withr::local_tempdir()
  f = file.path(td, "table.tsv")
  writeLines(c("ID\tval", "S1\ta", "S2\tb", "S3\tc"), f)

  expect_equal(count_rows_to_remove(f, ids = c("S1", "S3"), id_column = "ID"), 2)
})

test_that("count_rows_to_remove returns 0 for a file that doesn't exist", {
  expect_equal(count_rows_to_remove(file.path(withr::local_tempdir(), "missing.tsv"),
                                    ids = "S1"), 0L)
})

test_that("io_find_backups finds only the dated backups of that one file", {
  d = withr::local_tempdir()
  backups = c("S1_resistance_report_2026-12-02_UTC.tsv",
              "S1_resistance_report_2026-12-02_11-15-16_UTC.tsv",
              "S1_resistance_report_2026-11-01_+03.tsv")
  others = c("S1_resistance_report.tsv", "XS1_resistance_report_2026-12-02_UTC.tsv",
             "S10_resistance_report_2026-12-02_UTC.tsv",
             "S1_resistance_table_2026-12-02_UTC.tsv",
             "S1_resistance_report_notes.tsv")
  file.create(file.path(d, c(backups, others)))
  found = io_find_backups(file.path(d, "S1_resistance_report.tsv"))
  expect_setequal(basename(found), backups)
})

test_that("a removal plan includes the sample's report and table backups, even when the current files are gone", {
  master = withr::local_tempdir()
  res = file.path(master, "Resistance")
  dir.create(res)
  left = c("S1_resistance_report_2026-12-02_UTC.tsv",
           "S1_resistance_table_2026-12-02_UTC.tsv")
  file.create(file.path(res, c(left, "S2_resistance_report.tsv",
                               "S2_resistance_report_2026-12-02_UTC.tsv")))
  config = list(
    dirs = list(master_dir = master,
                all = list(resistance = "Resistance", kraken_summary = "Taxa_summary_all",
                           resmut_dir = "resistance_catalog",
                           comperative_analysis = list(topdir = "Comparative_analysis",
                                                       draftdirs = list(full_genome = "full_genome"),
                                                       Clusters = "Clusters"))),
    filenames = list(resistance = "ID_resistance_report.tsv",
                     resistance_table = "ID_resistance_table.tsv",
                     all_sample_ids = "SampleID_ALL", cluster_file = "groups.tab",
                     kraken_summary = list(summary_all_file = "Taxa_summary_all.tsv"),
                     resmut_catalg = list(mutations2samples = "mutations_in_our_samples.tab")))

  plan = find_sample_removal_targets("S1", config)

  expect_setequal(basename(plan$files_to_delete), left)
  expect_false(plan_is_empty(plan))
})

# Regression test (2026-12-24): files of a sample missing from SampleID_ALL were
# skipped without a message.
test_that("a removal plan finds the files of samples that aren't in SampleID_ALL", {
  master = withr::local_tempdir()
  ca = file.path(master, "Comparative_analysis")
  pt = file.path(ca, "full_genome", "Position_Tables")
  called = file.path(ca, "full_genome", "Called")
  dir.create(pt, recursive = TRUE)
  dir.create(called)
  writeLines(c("S1\tL1", "S3\tL3"), file.path(ca, "SampleID_ALL"))
  # Links to a missing target, as in Docker without the directory mounted
  idlibs = c("S1_L1", "S1_L9", "S1b_L2", "S1b-seq1_L2", "S1b_x_L2", "XS1b_L2", "S3_L3")
  file.symlink("/not_mounted/x", file.path(pt, paste0(idlibs, ".gatk_position_table.tab")))
  for (type in c("variants", "uncovered"))
    file.symlink("/not_mounted/x", file.path(called, paste0(
      idlibs, ".gatk_position_", type, "_cf4_cr4_fr75_ph4_outmode000.tab")))
  config = list(
    dirs = list(master_dir = master,
                all = list(resistance = "Resistance", kraken_summary = "Taxa_summary_all",
                           resmut_dir = "resistance_catalog",
                           comperative_analysis = list(topdir = "Comparative_analysis",
                                                       draftdirs = list(full_genome = "full_genome"),
                                                       Clusters = "Clusters"))),
    filenames = list(resistance = "ID_resistance_report.tsv",
                     resistance_table = "ID_resistance_table.tsv",
                     all_sample_ids = "SampleID_ALL", cluster_file = "groups.tab",
                     kraken_summary = list(summary_all_file = "Taxa_summary_all.tsv"),
                     resmut_catalg = list(mutations2samples = "mutations_in_our_samples.tab")),
    filename_patterns = list(pos_tab = "gatk_position_table.tab",
                             called_varaint = "gatk_position_variants_.*tab$",
                             called_uncovered = "gatk_position_uncovered_.*tab$"))
  found = function(ids) sub("\\..*", "", basename(
    find_sample_removal_targets(ids, config)$files_to_delete))

  expect_equal(found("S1b"), rep("S1b_L2", 3))
  # A listed sample still only gets the files of its own library number
  expect_equal(found("S1"), rep("S1_L1", 3))
  expect_setequal(found(c("S1", "S1b")), c("S1_L1", "S1b_L2"))
  expect_length(found("S9"), 0)
})

restore_test_setup = function(envir = parent.frame()) {
  master = withr::local_tempdir(.local_envir = envir)
  projects = file.path(master, c("run_a", "run_b"))
  lapply(projects, dir.create)
  config = list(dirs = list(master_dir = master,
                            all = list(sample_directory = "Sample_directory")),
                filenames = list(sample_directory = "sample_directory.tsv"))
  metadata = data.frame(ID = c("S1", "S2"), LibNumber = c("L1", "L2"))
  for (p in projects) record_sample_directory(metadata, p, config)
  mark_sample_removed(c("S1", "S2"), config)
  read = function() {
    x = io_read_table(file.path(master, "Sample_directory", "sample_directory.tsv"))
    x$removed[is.na(x$removed)] = ""
    setNames(x$removed, paste(x$ID, basename(x$project_dir)))
  }
  list(config = config, projects = projects, read = read)
}

test_that("registering a removed sample again from the same project clears only that project's mark", {
  t = restore_test_setup()
  record_sample_directory(data.frame(ID = "S1", LibNumber = "L1"), t$projects[1], t$config)

  expect_equal(t$read(), c("S1 run_a" = "", "S2 run_a" = "removed",
                           "S1 run_b" = "removed", "S2 run_b" = "removed"))
})

test_that("mark_sample_restored leaves other samples and projects alone", {
  t = restore_test_setup()
  mark_sample_restored("S2", t$projects[2], t$config)
  mark_sample_restored("S9", t$projects[1], t$config)

  expect_equal(t$read(), c("S1 run_a" = "removed", "S2 run_a" = "removed",
                           "S1 run_b" = "removed", "S2 run_b" = ""))
})
