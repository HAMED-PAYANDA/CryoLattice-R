# tests/testthat/test-conformal_ad_xai.R
library(testthat)

test_that("Conformal intervals and Applicability Domain satisfy statistical invariants", {
  skip_if_not(exists("uq_ad", envir = .GlobalEnv), "Run fit_conformal_and_ad() before this check")
  res <- get("uq_ad", envir = .GlobalEnv)
  scr <- res$holdout_screen
  
  # Physical non-negativity & ordering invariants
  expect_true(all(scr$cv_lower >= 0))
  expect_true(all(scr$cv_lower <= scr$cv_upper))
  expect_true(all(scr$mondrian_lower >= 0))
  expect_true(all(scr$mondrian_lower <= scr$lgb_pred + 1e-6))
  expect_true(all(scr$lgb_pred <= scr$mondrian_upper + 1e-6))
  
  # Empirical holdout coverage stays close to 90% nominal target
  expect_gte(mean(scr$cv_covered), 0.80)
  expect_gte(mean(scr$mondrian_covered), 0.80)
  
  # Applicability Domain percentiles strictly bounded in [0, 100] with zero NAs
  expect_false(any(is.na(scr$ad_pctl)))
  expect_true(all(scr$ad_pctl >= 0 & scr$ad_pctl <= 100))
})

test_that("TreeSHAP matrix and DALEX ALE profiles are populated cleanly", {
  skip_if_not(exists("xai_res", envir = .GlobalEnv), "Run compute_physics_xai() before this check")
  xai <- get("xai_res", envir = .GlobalEnv)
  
  expect_gt(nrow(xai$global_shap_importance), 50)
  expect_false(any(is.na(xai$global_shap_importance$mean_abs_shap_K)))
  expect_equal(nrow(xai$family_shap_top5), 25)
  expect_gt(nrow(xai$ale_table), 20)
})
