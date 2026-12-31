# R/06_physics_xai.R
# Multicollinearity-aware physics explainability:
# Exact TreeSHAP (global + family-stratified + local flagship breakdowns)
# and DALEX Accumulated Local Effects (ALE) profiles.

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(tibble)
  library(recipes)
  library(workflows)
  library(treeshap)
  library(DALEX)
})

#' Compute exact TreeSHAP attributions and family-grouped ALE profiles on holdout materials
compute_physics_xai <- function(regimes, ens,
                                n_shap_per_family = 60L,
                                n_ale_sample = 400L,
                                seed = 2026L) {
  set.seed(seed)
  train_df <- regimes$train_data
  test_df  <- regimes$test_data
  
  # Extract baked numeric predictor data.frames matching the production workflow
  prepped_rec <- workflows::extract_recipe(ens$lgb_wf)
  train_x <- recipes::bake(prepped_rec, new_data = train_df, recipes::all_predictors()) |>
    as.data.frame()
  
  # Stratified holdout sample across all 5 superconductor families for TreeSHAP
  shap_meta <- test_df |>
    mutate(.test_row = row_number()) |>
    group_by(material_family) |>
    slice_sample(n = n_shap_per_family) |>
    ungroup()
  
  explain_x <- recipes::bake(prepped_rec, new_data = shap_meta, recipes::all_predictors()) |>
    as.data.frame()
  
  # Reference subsample (1,500 training materials) for fast unified tree cover recalculation
  ref_idx <- sample.int(nrow(train_x), size = min(1500L, nrow(train_x)))
  ref_x   <- train_x[ref_idx, , drop = FALSE]
  
  # -------------------------------------------------------------------------
  # 1. Exact TreeSHAP via lightgbm.unify (with safe ranger.unify fallback)
  # -------------------------------------------------------------------------
  message("[XAI 1/2] Computing exact TreeSHAP values for ", nrow(explain_x), " stratified holdout materials...")
  lgb_engine <- workflows::extract_fit_engine(ens$lgb_wf)
  
  unify_res <- tryCatch(
    list(
      model_type = "lightgbm",
      unified    = treeshap::lightgbm.unify(lgb_engine, ref_x)
    ),
    error = function(e) {
      message("  [Info] lightgbm.unify notice (", conditionMessage(e), "); falling back to ranger.unify.")
      rf_engine <- workflows::extract_fit_engine(ens$rf_wf)
      list(
        model_type = "ranger",
        unified    = treeshap::ranger.unify(rf_engine, ref_x)
      )
    }
  )
  
  shap_obj <- treeshap::treeshap(
    unified_model = unify_res$unified,
    x             = explain_x,
    interactions  = FALSE,
    verbose       = FALSE
  )
  
  shap_mat <- as.matrix(shap_obj$shaps)
  
  # Global mean |SHAP| importance (units: Kelvin)
  global_shap_importance <- tibble(
    feature         = colnames(shap_mat),
    mean_abs_shap_K = colMeans(abs(shap_mat)),
    mean_shap_K     = colMeans(shap_mat)
  ) |>
    arrange(desc(mean_abs_shap_K)) |>
    mutate(across(where(is.numeric), ~ round(.x, 3)))
  
  # Family-stratified top 5 physical drivers (reveals distinct physics per family)
  shap_long <- as_tibble(shap_mat) |>
    mutate(material_family = shap_meta$material_family) |>
    pivot_longer(
      cols      = -material_family,
      names_to  = "feature",
      values_to = "shap_K"
    )
  
  family_shap_top5 <- shap_long |>
    group_by(material_family, feature) |>
    summarise(
      mean_abs_shap_K = round(mean(abs(shap_K)), 3),
      mean_shap_K     = round(mean(shap_K), 3),
      .groups = "drop"
    ) |>
    group_by(material_family) |>
    slice_max(order_by = mean_abs_shap_K, n = 5, with_ties = FALSE) |>
    ungroup()
  
  # Local SHAP breakdown for the highest-Tc flagship material in each family
  flagship_idx <- shap_meta |>
    mutate(.shap_row = row_number()) |>
    group_by(material_family) |>
    slice_max(order_by = critical_temp, n = 1, with_ties = FALSE) |>
    ungroup()
  
  flagship_local_shap <- purrr::pmap_dfr(
    list(flagship_idx$.shap_row, flagship_idx$material, flagship_idx$material_family, flagship_idx$critical_temp),
    function(r_idx, mat, fam, tc_true) {
      vals <- shap_mat[r_idx, ]
      top_ord <- order(abs(vals), decreasing = TRUE)[1:5]
      tibble(
        material_family = fam,
        material        = mat,
        true_tc_K       = round(tc_true, 2),
        feature         = names(vals)[top_ord],
        shap_contrib_K  = round(as.numeric(vals[top_ord]), 2)
      )
    }
  )
  
  # -------------------------------------------------------------------------
  # 2. Multicollinearity-Aware Accumulated Local Effects (ALE) via DALEX
  # -------------------------------------------------------------------------
  top_ale_vars <- global_shap_importance$feature[1:4]
  message("[XAI 2/2] Computing DALEX Accumulated Local Effects (ALE) for: ", paste(top_ale_vars, collapse = ", "))
  
  ale_idx <- sample.int(nrow(test_df), size = min(n_ale_sample, nrow(test_df)))
  ale_df  <- test_df[ale_idx, , drop = FALSE]
  
  pred_fn <- function(model, newdata) {
    pmax(stats::predict(model, new_data = newdata)$.pred, 0)
  }
  
  dalex_explainer <- DALEX::explain(
    model            = ens$lgb_wf,
    data             = ale_df |> select(-critical_temp),
    y                = ale_df$critical_temp,
    predict_function = pred_fn,
    label            = "CryoLattice_LightGBM",
    verbose          = FALSE
  )
  
  ale_profiles <- DALEX::model_profile(
    explainer = dalex_explainer,
    variables = top_ale_vars,
    groups    = "material_family",
    type      = "accumulated",
    N         = nrow(ale_df)
  )
  
  list(
    shap_engine            = unify_res$model_type,
    shap_obj               = shap_obj,
    shap_meta              = shap_meta,
    global_shap_importance = global_shap_importance,
    family_shap_top5       = family_shap_top5,
    flagship_local_shap    = flagship_local_shap,
    top_ale_vars           = top_ale_vars,
    ale_profiles           = ale_profiles,
    ale_table              = as_tibble(ale_profiles$agr_profiles)
  )
}
