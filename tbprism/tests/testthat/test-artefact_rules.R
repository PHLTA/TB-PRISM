# The rules used to run only on mutations missing from the catalog,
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

test_that("the fbiC Ala855fs deletion is dropped at any frequency", {
  other = calls(1305500, "A", "G", 100, 0.5)
  for (freq in c(0.03, 0.7, 1)) {
    v = rbind(calls(1305494, fbiC_ref, "C", 100, freq), other)
    expect_equal(find_mut(v)$ID, "OUR_3")
    # Same when it is not in the catalog
    expect_equal(find_mut(v, catalog[-3, ])$ID, "OUR_3")
  }
  # Two repeat units, the other form WHO lists as Ala855fs
  two_units = paste0(fbiC_ref, substring(fbiC_ref, 2))
  v = rbind(calls(1305494, two_units, "C", 100, 1), other)
  expect_equal(find_mut(v, catalog[-3, ])$ID, "OUR_3")
})

test_that("only the fbiC allele of a multi-allele site is dropped", {
  v = calls(1305494, fbiC_ref, paste0("C,T", substring(fbiC_ref, 2)), 100, "0.6,0.4")
  mcatalog = rbind(catalog, data.frame(POS = 1305494, REF = "C", ALT = "T", ID = "OUR_4"))
  expect_equal(find_mut(v, mcatalog)$ID, "OUR_4")
})

test_that("other fbiC deletions near Ala855 are kept", {
  # 62 bp at 1305491 changes the end of the gene (WHO: fbiC_LoF)
  lof_ref = paste0("CGC", substr(fbiC_ref, 1, 60))
  v = calls(c(1305491, 1305494), c(lof_ref, substr(fbiC_ref, 1, 62)), "C", 100, 1)
  mcatalog = data.frame(POS = v$POS, REF = v$REF, ALT = v$ALT, ID = c("WHO_38465", "OUR_5"))
  expect_equal(find_mut(v, mcatalog)$ID, c("WHO_38465", "OUR_5"))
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
