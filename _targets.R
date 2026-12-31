# _targets.R
# Deterministic, end-to-end CryoLattice-R materials informatics DAG.

library(targets)
library(tarchetypes)

tar_option_set(
  packages = c(
    "tidyverse", "data.table", "tidymodels", "bonsai", "lightgbm",
    "xgboost", "ranger", "stacks", "glmnet", "torch",
    "probably", "applicable", "DALEX", "treeshap",
    "vetiver", "pins", "bundle", "curl", "digest"
  ),
  format = "rds"
)

# Automatically source all modular pipeline functions from R/
tar_source("R")

list(
  # Phase 2: Automated Ingestion, Leakage Audit & Chemistry Taxonomy
  tar_target(raw_files, fetch_uci_supercon("data/raw")),
  tar_target(ingested, ingest_and_audit_supercon(raw_files)),
  tar_target(
    enriched_clean,
    add_physics_features_and_taxonomy(ingested$clean_materials, ingested$element_cols)
  ),
  tar_target(taxonomy_summary, summarize_taxonomy(enriched_clean)),
  
  # Phase 3: Three-Tier Validation & 4-Family Heterogeneous Ensemble
  tar_target(
    regimes,
    build_validation_regimes(ingested$raw_fused, enriched_clean, ingested$element_cols, seed = 2026)
  ),
  tar_target(gap_bench, run_optimism_gap_benchmark(regimes)),
  tar_target(ensemble, train_cryolattice_ensemble(regimes, torch_epochs = 30L)),
  
  # Phase 4: Conformal Uncertainty, Applicability Domain & Physics Explainability
  tar_target(uq_ad, fit_conformal_and_ad(regimes, ensemble, level = 0.90)),
  tar_target(xai_res, compute_physics_xai(regimes, ensemble)),
  
  # Phase 5: Versioned Vetiver Pin & Serving/Reporting Artifact Bundle
  tar_target(
    serving_artifacts,
    export_cryolattice_artifacts(
      ingested         = ingested,
      taxonomy_summary = taxonomy_summary,
      regimes          = regimes,
      gap_bench        = gap_bench,
      ens              = ensemble,
      uq_ad            = uq_ad,
      xai_res          = xai_res
    )
  )
)
