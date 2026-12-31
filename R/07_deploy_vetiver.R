# R/07_deploy_vetiver.R
# Versioned vetiver model pinning, cross-session LightGBM bundling,
# and unified inference scoring (Tc + Mondrian 90% PI + PCA Applicability Domain).

suppressPackageStartupMessages({
  library(dplyr)
  library(tibble)
  library(pins)
  library(vetiver)
  library(bundle)
  library(applicable)
})

#' Score new or holdout superconductor rows with point Tc, Mondrian 90% PI, and OOD AD tier
score_superconductor_candidates <- function(new_df, serving_bundle, lgb_wf = NULL) {
  if (is.null(lgb_wf)) {
    lgb_wf <- bundle::unbundle(serving_bundle$bundled_lgb_wf)
  }
  
  preds <- pmax(as.numeric(stats::predict(lgb_wf, new_data = new_df)$.pred), 0)
  
  # Derive family if absent from raw inference payload
  if (!"material_family" %in% names(new_df)) {
    n_Cu <- if ("el_Cu" %in% names(new_df)) new_df$el_Cu else rep(0, nrow(new_df))
    n_O  <- if ("el_O"  %in% names(new_df)) new_df$el_O  else rep(0, nrow(new_df))
    n_Fe <- if ("el_Fe" %in% names(new_df)) new_df$el_Fe else rep(0, nrow(new_df))
    p_cols <- intersect(paste0("el_", c("P", "As", "Sb", "S", "Se", "Te")), names(new_df))
    b_cols <- intersect(paste0("el_", c("B", "C", "N")), names(new_df))
    n_pc  <- if (length(p_cols) > 0) rowSums(as.matrix(new_df[, p_cols, drop = FALSE])) else rep(0, nrow(new_df))
    n_bcn <- if (length(b_cols) > 0) rowSums(as.matrix(new_df[, b_cols, drop = FALSE])) else rep(0, nrow(new_df))
    
    fam <- dplyr::case_when(
      n_Cu > 0 & n_O > 0 ~ "Cuprate",
      n_Fe > 0 & n_pc > 0 ~ "Iron_Based",
      n_O > 0 ~ "Other_Oxide",
      n_bcn > 0 ~ "Boride_Carbide_Nitride",
      TRUE ~ "Metallic_Alloy_Intermetallic"
    )
  } else {
    fam <- as.character(new_df$material_family)
  }
  
  q_map <- stats::setNames(
    serving_bundle$mondrian_quantiles$q_halfwidth_K,
    as.character(serving_bundle$mondrian_quantiles$material_family)
  )
  q_hw <- unname(q_map[fam])
  q_hw[is.na(q_hw)] <- serving_bundle$q_global
  
  ad_scores <- applicable::score(
    serving_bundle$ad_pca_model,
    new_data = new_df[, serving_bundle$ad_pred_cols, drop = FALSE]
  )
  
  mat_label <- if ("material" %in% names(new_df)) as.character(new_df$material) else paste0("Candidate_", seq_len(nrow(new_df)))
  
  tibble(
    material         = mat_label,
    material_family  = fam,
    tc_pred_K        = round(preds, 2),
    mondrian_lower_K = round(pmax(preds - q_hw, 0), 2),
    mondrian_upper_K = round(preds + q_hw, 2),
    pi_width_K       = round((preds + q_hw) - pmax(preds - q_hw, 0), 2),
    ad_pctl          = round(ad_scores$distance_pctl, 2),
    ad_tier          = dplyr::case_when(
      ad_scores$distance_pctl < 75 ~ "In_Domain (<75%)",
      ad_scores$distance_pctl < 90 ~ "Borderline (75-90%)",
      TRUE                         ~ "OOD_Alert (>=90%)"
    ),
    ln2_confident    = (pmax(preds - q_hw, 0) >= 77) & (ad_scores$distance_pctl < 90)
  )
}

#' Export versioned vetiver pin + unified serving/reporting bundle inside models/pins_local
export_cryolattice_artifacts <- function(ingested, taxonomy_summary, regimes,
                                         gap_bench, ens, uq_ad, xai_res,
                                         pin_dir = "models/pins_local") {
  dir.create(pin_dir, recursive = TRUE, showWarnings = FALSE)
  board <- pins::board_folder(pin_dir, versioned = TRUE)
  
  # 1. Bundle LightGBM workflow so C++ booster pointers survive cross-session serialization
  bundled_lgb <- bundle::bundle(ens$lgb_wf)
  
  # 2. Pin versioned vetiver model artifact
  v_model <- vetiver::vetiver_model(
    model       = ens$lgb_wf,
    model_name  = "cryolattice_tc_lgb",
    description = "CryoLattice-R LightGBM superconductor Tc predictor (Chemical-System-Grouped CV)"
  )
  vetiver::vetiver_pin_write(board, v_model)
  
  # 3. Export unified lightweight bundle for Plumber API, Shiny Workbench & Quarto Manuscript
  serving_bundle <- list(
    model_name             = "cryolattice_tc_lgb",
    created_at             = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"),
    r_version              = R.version.string,
    conformal_level        = uq_ad$level,
    bundled_lgb_wf         = bundled_lgb,
    mondrian_quantiles     = uq_ad$mondrian_quantiles,
    q_global               = uq_ad$q_global,
    ad_pca_model           = uq_ad$ad_pca_model,
    ad_pred_cols           = uq_ad$ad_pred_cols,
    audit_report           = ingested$audit_report,
    taxonomy_summary       = taxonomy_summary,
    optimism_gap_table     = gap_bench$optimism_gap_table,
    lofo_by_family         = gap_bench$lofo_by_family,
    holdout_leaderboard    = ens$holdout_leaderboard,
    meta_weights           = ens$meta_weights,
    conformal_global       = uq_ad$conformal_global,
    conformal_by_family    = uq_ad$conformal_by_family,
    ad_error_audit         = uq_ad$ad_error_audit,
    top_ln2_candidates     = uq_ad$top_ln2_candidates,
    holdout_screen         = uq_ad$holdout_screen,
    holdout_features       = regimes$test_data,
    global_shap_importance = xai_res$global_shap_importance,
    family_shap_top5       = xai_res$family_shap_top5,
    flagship_local_shap    = xai_res$flagship_local_shap,
    top_ale_vars           = xai_res$top_ale_vars,
    ale_table              = xai_res$ale_table
  )
  
  bundle_path <- file.path(pin_dir, "cryolattice_serving_bundle.rds")
  saveRDS(serving_bundle, bundle_path)
  message("[Deploy] Pinned vetiver model + wrote serving bundle to: ", bundle_path)
  
  list(
    pin_dir     = pin_dir,
    model_name  = "cryolattice_tc_lgb",
    bundle_path = bundle_path
  )
}
