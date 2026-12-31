# R/05_conformal_ad.R
# Distribution-free Conformal Prediction (Global CV+ vs. Mondrian Family-Conditional)
# and PCA Applicability Domain (OOD) reliability scoring.

suppressPackageStartupMessages({
  library(dplyr)
  library(tibble)
  library(tidymodels)
  library(bonsai)
  library(probably)
  library(applicable)
})

#' Fit Global CV+ Conformal (probably), Mondrian Family-Conditional Conformal,
#' and PCA Applicability Domain (applicable) strictly on training data.
fit_conformal_and_ad <- function(regimes, ens, level = 0.90,
                                 n_cores = max(1L, parallel::detectCores() - 1L)) {
  train_df <- regimes$train_data
  test_df  <- regimes$test_data
  folds    <- regimes$regime_b_grouped
  alpha    <- 1 - level
  
  # -------------------------------------------------------------------------
  # 1. Global CV+ Conformal Inference (Barber et al.) via probably
  # -------------------------------------------------------------------------
  message("[UQ 1/3] Fitting CV+ Conformal Prediction (", round(100 * level), "% nominal) via probably...")
  best_lgb_params <- tune::select_best(ens$lgb_res, metric = "rmse")
  
  best_lgb_spec <- parsnip::boost_tree(
    trees      = best_lgb_params$trees,
    tree_depth = best_lgb_params$tree_depth,
    learn_rate = 0.04,
    min_n      = 15,
    mtry       = 0.7
  ) |>
    parsnip::set_engine("lightgbm", counts = FALSE, num_threads = n_cores, verbose = -1) |>
    parsnip::set_mode("regression")
  
  best_lgb_wf <- workflows::workflow() |>
    workflows::add_recipe(build_tree_recipe(train_df)) |>
    workflows::add_model(best_lgb_spec)
  
  cv_extract_res <- tune::fit_resamples(
    best_lgb_wf,
    resamples = folds,
    control   = tune::control_resamples(save_pred = TRUE, extract = I)
  )
  
  cv_conformal_obj <- probably::int_conformal_cv(cv_extract_res)
  cv_test_raw <- predict(cv_conformal_obj, new_data = test_df, level = level)
  
  # Enforce physical non-negativity (Tc >= 0 K)
  cv_test_intervals <- cv_test_raw |>
    transmute(
      cv_pred  = pmax(.pred, 0),
      cv_lower = pmax(.pred_lower, 0),
      cv_upper = pmax(.pred_upper, 0),
      cv_width = cv_upper - cv_lower
    )
  
  # -------------------------------------------------------------------------
  # 2. Mondrian (Family-Conditional) Conformal Calibration for Heteroscedasticity
  # -------------------------------------------------------------------------
  message("[UQ 2/3] Calibrating Mondrian Family-Conditional Conformal quantiles...")
  oof_res_tbl <- ens$oof_predictions |>
    mutate(abs_res = abs(truth - lightgbm))
  
  # Global finite-sample conformal quantile (fallback if an unseen family appears)
  n_all <- nrow(oof_res_tbl)
  q_global <- as.numeric(stats::quantile(
    oof_res_tbl$abs_res,
    probs = min(1, ceiling((1 - alpha) * (n_all + 1)) / n_all),
    type  = 1
  ))
  
  mondrian_quantiles <- oof_res_tbl |>
    group_by(material_family) |>
    summarise(
      n_cal = n(),
      q_level = min(1, ceiling((1 - alpha) * (n() + 1)) / n()),
      q_halfwidth_K = as.numeric(stats::quantile(abs_res, probs = q_level, type = 1)),
      .groups = "drop"
    )
  
  # -------------------------------------------------------------------------
  # 3. PCA Applicability Domain (OOD Detection) via applicable
  # -------------------------------------------------------------------------
  message("[UQ 3/3] Fitting PCA Applicability Domain (95% variance threshold) via applicable...")
  prepped_tree <- workflows::extract_recipe(ens$lgb_wf)
  ad_pred_cols <- names(recipes::bake(prepped_tree, new_data = train_df[1, ], recipes::all_predictors()))
  
  ad_recipe <- recipes::recipe(~ ., data = train_df[, ad_pred_cols, drop = FALSE]) |>
    recipes::step_impute_median(recipes::all_numeric_predictors()) |>
    recipes::step_zv(recipes::all_numeric_predictors()) |>
    recipes::step_normalize(recipes::all_numeric_predictors())
  
  ad_pca_model <- applicable::apd_pca(
    ad_recipe,
    data      = train_df[, ad_pred_cols, drop = FALSE],
    threshold = 0.95
  )
  
  ad_test_scores <- applicable::score(
    ad_pca_model,
    new_data = test_df[, ad_pred_cols, drop = FALSE]
  )
  
  # -------------------------------------------------------------------------
  # 4. Assemble Unified Holdout Screening & Diagnostics Table
  # -------------------------------------------------------------------------
  holdout_screen <- ens$test_predictions |>
    select(material, material_family, chemsys_key, truth, lgb_pred = lightgbm) |>
    bind_cols(cv_test_intervals) |>
    left_join(
      mondrian_quantiles |> select(material_family, q_halfwidth_K),
      by = "material_family"
    ) |>
    mutate(
      q_halfwidth_K  = coalesce(q_halfwidth_K, q_global),
      mondrian_lower = pmax(lgb_pred - q_halfwidth_K, 0),
      mondrian_upper = lgb_pred + q_halfwidth_K,
      mondrian_width = mondrian_upper - mondrian_lower,
      cv_covered       = (truth >= cv_lower) & (truth <= cv_upper),
      mondrian_covered = (truth >= mondrian_lower) & (truth <= mondrian_upper),
      abs_err_K        = abs(truth - lgb_pred),
      ad_distance      = ad_test_scores$distance,
      ad_pctl          = ad_test_scores$distance_pctl,
      ad_tier = factor(
        case_when(
          ad_pctl < 75 ~ "In_Domain (<75%)",
          ad_pctl < 90 ~ "Borderline (75-90%)",
          TRUE         ~ "OOD_Alert (>=90%)"
        ),
        levels = c("In_Domain (<75%)", "Borderline (75-90%)", "OOD_Alert (>=90%)")
      )
    )
  
  # Summary 1: Global vs. Mondrian Conformal Coverage & Width by Family
  conformal_by_family <- holdout_screen |>
    group_by(material_family) |>
    summarise(
      n = n(),
      cv_cov_pct        = round(100 * mean(cv_covered), 1),
      cv_width_K        = round(mean(cv_width), 1),
      mondrian_cov_pct  = round(100 * mean(mondrian_covered), 1),
      mondrian_width_K  = round(mean(mondrian_width), 1),
      .groups = "drop"
    )
  
  conformal_global <- tibble(
    method       = c("Global_CV_Plus (probably)", "Mondrian_Family_Conditional"),
    nominal_pct  = round(100 * level, 1),
    coverage_pct = c(
      round(100 * mean(holdout_screen$cv_covered), 1),
      round(100 * mean(holdout_screen$mondrian_covered), 1)
    ),
    mean_width_K = c(
      round(mean(holdout_screen$cv_width), 1),
      round(mean(holdout_screen$mondrian_width), 1)
    ),
    min_family_cov_pct = c(
      min(conformal_by_family$cv_cov_pct),
      min(conformal_by_family$mondrian_cov_pct)
    )
  )
  
  # Summary 2: Does the Applicability Domain catch higher real-world prediction errors?
  ad_error_audit <- holdout_screen |>
    group_by(ad_tier) |>
    summarise(
      n = n(),
      share_pct        = round(100 * n() / nrow(holdout_screen), 1),
      rmse_K           = round(sqrt(mean((truth - lgb_pred)^2)), 2),
      mae_K            = round(mean(abs_err_K), 2),
      mondrian_cov_pct = round(100 * mean(mondrian_covered), 1),
      .groups = "drop"
    )
  
  # Summary 3: Top High-Confidence In-Domain Liquid-Nitrogen Candidates (Lower 90% PI >= 77 K)
  top_ln2_candidates <- holdout_screen |>
    filter(ad_pctl < 90, mondrian_lower >= 77) |>
    arrange(desc(mondrian_lower)) |>
    select(material, material_family, truth, lgb_pred, mondrian_lower, mondrian_upper, ad_pctl) |>
    mutate(across(where(is.numeric), ~ round(.x, 2))) |>
    slice_head(n = 10)
  
  list(
    level               = level,
    cv_conformal_obj    = cv_conformal_obj,
    mondrian_quantiles  = mondrian_quantiles,
    q_global            = q_global,
    ad_pca_model        = ad_pca_model,
    ad_pred_cols        = ad_pred_cols,
    holdout_screen      = holdout_screen,
    conformal_global    = conformal_global,
    conformal_by_family = conformal_by_family,
    ad_error_audit      = ad_error_audit,
    top_ln2_candidates  = top_ln2_candidates
  )
}
