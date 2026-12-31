# R/03_validation_splits.R
# Three-tier leakage-free validation splits & leakage-guarded tidymodels recipes.

suppressPackageStartupMessages({
  library(dplyr)
  library(tibble)
  library(rsample)
  library(recipes)
})

#' Compute sorted elemental system key (e.g., "Ba-Cu-O-Y") to block doping-series leakage
add_chemsys_key <- function(df, element_cols) {
  elem_mat <- as.matrix(df[, element_cols, drop = FALSE])
  clean_names <- sub("^el_", "", colnames(elem_mat))
  
  chemsys_key <- apply(elem_mat, 1, function(r) {
    nz <- which(r > 0)
    if (length(nz) == 0) return("EMPTY")
    paste(sort(clean_names[nz]), collapse = "-")
  })
  
  df |> mutate(chemsys_key = chemsys_key)
}

#' Build all three validation regimes + strict untouched chemical-system holdout test set
build_validation_regimes <- function(raw_fused, enriched_clean, element_cols, seed = 2026) {
  set.seed(seed)
  
  # Ensure both tables carry the chemical-system key
  enriched_clean <- add_chemsys_key(enriched_clean, element_cols)
  
  # Regime A: Naive 5-fold random CV on RAW 21,263 records (reproduces literature leakage trap)
  regime_a_naive <- rsample::vfold_cv(raw_fused, v = 5)
  
  # Strict 80/20 holdout split grouped by chemical system (zero shared Ba-Cu-O-Y systems)
  # material_family is constant within chemsys_key, enabling safe stratification
  set.seed(seed)
  chemsys_split <- rsample::group_initial_split(
    enriched_clean,
    group = chemsys_key,
    prop = 0.80,
    strata = material_family
  )
  train_data <- rsample::training(chemsys_split)
  test_data  <- rsample::testing(chemsys_split)
  
  # Regime B: 5-fold Chemical-System-Grouped CV inside train_data
  set.seed(seed)
  regime_b_grouped <- rsample::group_vfold_cv(
    train_data,
    group = chemsys_key,
    v = 5,
    balance = "observations"
  )
  
  # Regime C: Leave-One-Family-Out (LOFO) zero-shot extrapolation across all 5 physical families
  regime_c_lofo <- rsample::group_vfold_cv(
    enriched_clean,
    group = material_family,
    v = NULL
  )
  
  list(
    enriched_clean = enriched_clean,
    chemsys_split = chemsys_split,
    train_data = train_data,
    test_data = test_data,
    regime_a_naive = regime_a_naive,
    regime_b_grouped = regime_b_grouped,
    regime_c_lofo = regime_c_lofo
  )
}

#' Strictly non-predictor metadata and post-hoc/target-derived columns (never allowed as inputs)
get_non_predictor_cols <- function() {
  c(
    "row_id", "material", "stoich_key", "desc_hash", "chemsys_key",
    "material_family", "n_measurements", "tc_exp_sd", "phys_is_ln2_regime"
  )
}

#' Tree/boosting recipe: drops target-derived & ID metadata, removes zero-variance elements
build_tree_recipe <- function(train_df) {
  id_cols <- intersect(get_non_predictor_cols(), names(train_df))
  
  recipes::recipe(critical_temp ~ ., data = train_df) |>
    recipes::update_role(dplyr::all_of(id_cols), new_role = "id") |>
    recipes::update_role_requirements(role = "id", bake = FALSE) |>
    recipes::step_zv(recipes::all_predictors())
}

#' Neural-network recipe: adds Yeo-Johnson skew correction + zero-mean/unit-variance scaling
build_nn_recipe <- function(train_df) {
  build_tree_recipe(train_df) |>
    recipes::step_impute_median(recipes::all_numeric_predictors()) |>
    recipes::step_YeoJohnson(recipes::all_numeric_predictors()) |>
    recipes::step_normalize(recipes::all_numeric_predictors())
}
