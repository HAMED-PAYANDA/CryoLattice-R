# tests/testthat/test-ingest_audit.R
library(testthat)

source("../../R/01_ingest_audit.R")
source("../../R/02_chemistry_taxonomy.R")

test_that("Scale-invariant stoichiometry key merges scaled formulas", {
  m <- matrix(c(1, 2, 3, 7, 2, 4, 6, 14), nrow = 2, byrow = TRUE)
  colnames(m) <- c("Y", "Ba", "Cu", "O")
  keys <- compute_stoich_key(m)
  expect_equal(keys[1], keys[2])
})

test_that("Clean deduplicated dataset has zero stoichiometry duplicates and valid orbital fractions", {
  raw_files <- fetch_uci_supercon(raw_dir = "../../data/raw")
  ingested <- ingest_and_audit_supercon(raw_files)
  enriched <- add_physics_features_and_taxonomy(
    ingested$clean_materials,
    ingested$element_cols
  )
  
  expect_equal(nrow(enriched), dplyr::n_distinct(enriched$stoich_key))
  expect_false(any(is.na(enriched$material_family)))
  
  block_sum <- enriched$phys_s_block_frac + enriched$phys_p_block_frac +
    enriched$phys_d_block_frac + enriched$phys_f_block_frac
  expect_true(all(abs(block_sum - 1) < 1e-6))
})

