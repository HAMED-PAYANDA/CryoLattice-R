# api/plumber.R
# Production Plumber REST API for CryoLattice-R Superconductor Tc + UQ + OOD Screening.

suppressPackageStartupMessages({
  library(plumber)
  library(jsonlite)
  library(dplyr)
  library(tibble)
  library(bundle)
  library(bonsai)
  library(lightgbm)
  library(applicable)
})

# Resolve project root cleanly whether launched from project root or api/
resolve_root <- function() {
  if (file.exists("models/pins_local/cryolattice_serving_bundle.rds")) return(".")
  if (file.exists("../models/pins_local/cryolattice_serving_bundle.rds")) return("..")
  stop("CryoLattice serving bundle not found. Run export_cryolattice_artifacts() or targets::tar_make() first.")
}

ROOT_DIR <- resolve_root()
source(file.path(ROOT_DIR, "R/07_deploy_vetiver.R"))

SERVING_BUNDLE <- readRDS(file.path(ROOT_DIR, "models/pins_local/cryolattice_serving_bundle.rds"))
LGB_WF_LIVE    <- bundle::unbundle(SERVING_BUNDLE$bundled_lgb_wf)

#* @apiTitle CryoLattice-R Materials Informatics Inference API
#* @apiDescription Leakage-free superconductor critical temperature (Tc) prediction with Mondrian 90% conformal bounds and PCA Applicability Domain OOD alerting.
#* @apiVersion 1.0.0

#* Health & model metadata check
#* @get /health
function() {
  list(
    status          = "ok",
    model_name      = SERVING_BUNDLE$model_name,
    conformal_level = SERVING_BUNDLE$conformal_level,
    created_at      = SERVING_BUNDLE$created_at,
    n_holdout_catalog = nrow(SERVING_BUNDLE$holdout_features),
    families        = as.character(SERVING_BUNDLE$mondrian_quantiles$material_family)
  )
}

#* Retrieve 3-tier Optimism-Gap benchmark, holdout leaderboard, and conformal calibration audit
#* @get /metrics
function() {
  list(
    leakage_audit       = SERVING_BUNDLE$audit_report,
    optimism_gap        = SERVING_BUNDLE$optimism_gap_table,
    lofo_by_family      = SERVING_BUNDLE$lofo_by_family,
    holdout_leaderboard = SERVING_BUNDLE$holdout_leaderboard,
    conformal_global    = SERVING_BUNDLE$conformal_global,
    conformal_by_family = SERVING_BUNDLE$conformal_by_family
  )
}

#* Screen a superconductor by formula from the untouched holdout catalog (quick demo endpoint)
#* @param material Chemical formula string (e.g., "Hg1Ba2Ca2Cu3O8")
#* @get /screen_formula
function(material = "Hg1Ba2Ca2Cu3O8") {
  hit <- SERVING_BUNDLE$holdout_features |>
    dplyr::filter(.data$material == !!material) |>
    dplyr::slice_head(n = 1)
  
  if (nrow(hit) == 0) {
    return(list(
      error = paste0("Formula '", material, "' not found in holdout catalog."),
      sample_available_formulas = head(SERVING_BUNDLE$top_ln2_candidates$material, 5)
    ))
  }
  
  scored <- score_superconductor_candidates(hit, SERVING_BUNDLE, LGB_WF_LIVE)
  scored |> dplyr::mutate(true_tc_K = round(hit$critical_temp, 2))
}

#* Predict Tc, Mondrian 90% PI, and Applicability Domain OOD alert from a JSON feature payload
#* @post /predict
function(req) {
  payload <- jsonlite::fromJSON(req$postBody, simplifyDataFrame = TRUE)
  new_df  <- tibble::as_tibble(payload)
  
  missing_cols <- setdiff(SERVING_BUNDLE$ad_pred_cols, names(new_df))
  if (length(missing_cols) > 0) {
    return(list(
      error        = "Missing required predictor columns.",
      n_missing    = length(missing_cols),
      first_missing = head(missing_cols, 10)
    ))
  }
  
  score_superconductor_candidates(new_df, SERVING_BUNDLE, LGB_WF_LIVE)
}
