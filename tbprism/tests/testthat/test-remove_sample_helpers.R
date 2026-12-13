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
