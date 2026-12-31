# tests/testthat/test-validation_leakage.R
library(testthat)

source("../../R/01_ingest_audit.R")
source("../../R/02_chemistry_taxonomy.R")
source("../../R/03_validation_splits.R")

test_that("Zero chemical-system overlap across train/test and every grouped CV fold", {
  raw_files <- fetch_uci_supercon(raw_dir = "../../data/raw")
  ingested  <- ingest_and_audit_supercon(raw_files)
  enriched  <- add_physics_features_and_taxonomy(ingested$clean_materials, ingested$element_cols)
  regimes   <- build_validation_regimes(ingested$raw_fused, enriched, ingested$element_cols)
  
  # 1. Zero chemsys leakage between train and untouched test
  shared_chemsys <- intersect(regimes$train_data$chemsys_key, regimes$test_data$chemsys_key)
  expect_length(shared_chemsys, 0)
  
  # 2. Zero chemsys leakage inside any fold of Regime B
  for (sp in regimes$regime_b_grouped$splits) {
    tr_sys <- rsample::analysis(sp)$chemsys_key
    va_sys <- rsample::assessment(sp)$chemsys_key
    expect_length(intersect(tr_sys, va_sys), 0)
  }
  
  # 3. Target-derived & metadata columns are strictly excluded from predictors
  prepped <- recipes::prep(build_tree_recipe(regimes$train_data), training = regimes$train_data)
  baked_preds <- names(recipes::bake(prepped, new_data = NULL, recipes::all_predictors()))
  forbidden <- c("phys_is_ln2_regime", "tc_exp_sd", "n_measurements", "chemsys_key", "stoich_key")
  expect_length(intersect(baked_preds, forbidden), 0)
})
