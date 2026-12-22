# The artefact rules used to run only on mutations missing from the catalog,
# so they never reached the fbiC deletion (in the WHO catalog), nor
# 761152 T>A once a sample had added it to the local catalog.

fbiC_ref = "CGGCCTAGCCCCGGCGACGATGCCGGGTCGCGGGATGCGGCCCGTTGAGGAGCGGGGCAATCT"

calls = function(POS, REF, ALT, COV, FREQ)
  data.frame(POS = POS, REF = REF, ALT = ALT, COV = COV, FREQ = FREQ)

catalog = data.frame(POS = c(761152, 761152, 1305494, 1305500),
                     REF = c("T", "T", fbiC_ref, "A"),
                     ALT = c("A", "C", "C", "G"),
                     ID = c("OUR_1", "OUR_2", "WHO_38470", "OUR_3"))

find_mut = function(v, mcatalog = catalog)
  find_mutations_in_mcatalog(v, mcatalog, empty_region_table, NULL)

test_that("a catalogued 761152 T>A is dropped below 0.3 and kept from 0.3", {
  low = calls(c(761152, 1305500), c("T", "A"), c("A", "G"), 100, c(0.29, 0.5))
  expect_equal(find_mut(low)$ID, "OUR_3")
  expect_equal(find_mut(calls(761152, "T", "A", 100, 0.3))$ID, "OUR_1")
})

test_that("a sample whose only call is dropped gives an empty result", {
  expect_identical(find_mut(calls(761152, "T", "A", 100, 0.1)), character())
})

test_that("761152 T>A is dropped without being in the catalog", {
  v = calls(c(761152, 1305500), c("T", "A"), c("A", "G"), 100, c(0.1, 0.5))
  expect_equal(find_mut(v, catalog[-1, ])$ID, "OUR_3")
})

test_that("only the low-frequency T>A allele of a multi-allele site is dropped", {
  res = find_mut(calls(761152, "T", "A,C", 100, "0.1,0.6"))
  expect_equal(res$ID, "OUR_2")
  expect_equal(as.numeric(res$FREQ), 0.6)
})

test_that("the catalogued fbiC deletion is reported as fixed above 0.05", {
  res = find_mut(calls(1305494, fbiC_ref, "C", 100, 0.07))
  expect_equal(res$ID, "WHO_38470")
  expect_identical(c(res$COV, res$FREQ), c(7, 1))

  res = find_mut(calls(1305494, fbiC_ref, "C", 100, 0.05))
  expect_equal(c(res$COV, res$FREQ), c(100, 0.05))
})

test_that("a call overlapping the fbiC deletion does not stop the run", {
  v = calls(c(1305494, 1305500), c(fbiC_ref, "A"), c("C", "G"), 100, c(0.5, 0.2))
  res = find_mut(v, catalog)
  expect_setequal(res$ID, c("WHO_38470", "OUR_3"))
  # Neither in the catalog: both go through correct_vcfinfo()
  res = correct_vcfinfo(v, h37rv = NULL)
  expect_equal(res$FREQ[res$POS == 1305494], 1)
  expect_equal(res$FREQ[res$POS == 1305500], 0.2)
})

test_that("an annotated vcf whose only call is dropped gives NULL, not an error", {
  f = withr::local_tempfile(fileext = ".vcf")
  writeLines(c(
    "##fileformat=VCFv4.2",
    "##INFO=<ID=RO,Number=1,Type=Integer,Description=\"Ref reads\">",
    "##INFO=<ID=AO,Number=A,Type=Integer,Description=\"Alt reads\">",
    "##INFO=<ID=ANN,Number=.,Type=String,Description=\"Functional annotations: 'Allele | Annotation'\">",
    "#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO",
    "Chromosome\t761152\t.\tT\tA\t100\tPASS\tRO=90;AO=10;ANN=A|missense_variant"), f)
  vcf = vcfR::read.vcfR(f, verbose = FALSE)
  expect_null(parse_annotated_vcfinfo(vcf, h37rv = NULL))
})
