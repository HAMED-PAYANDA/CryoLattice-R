# R/01_ingest_audit.R
# Reproducible UCI SuperCon ingestion, row-aligned fusion, and leakage auditing.

suppressPackageStartupMessages({
  library(data.table)
  library(dplyr)
  library(tibble)
  library(curl)
  library(digest)
})

#' Download and extract UCI Superconductivity dataset (ID: 464) idempotently
fetch_uci_supercon <- function(raw_dir = "data/raw") {
  dir.create(raw_dir, recursive = TRUE, showWarnings = FALSE)
  
  zip_path <- file.path(raw_dir, "superconductivty_data.zip")
  train_path <- file.path(raw_dir, "train.csv")
  unique_m_path <- file.path(raw_dir, "unique_m.csv")
  
  # Official UCI archive URL (note UCI's original spelling: "superconductivty")
  uci_url <- "https://archive.ics.uci.edu/static/public/464/superconductivty+data.zip"
  
  if (!file.exists(train_path) || !file.exists(unique_m_path)) {
    message("[Ingest] Downloading UCI Superconductivity archive...")
    curl::curl_download(url = uci_url, destfile = zip_path, quiet = FALSE)
    utils::unzip(zip_path, exdir = raw_dir)
  } else {
    message("[Ingest] Raw CSV files already present in ", raw_dir, " — skipping download.")
  }
  
  stopifnot(
    "train.csv missing after extraction" = file.exists(train_path),
    "unique_m.csv missing after extraction" = file.exists(unique_m_path)
  )
  
  list(
    train_path = train_path,
    unique_m_path = unique_m_path,
    train_sha256 = digest::digest(file = train_path, algo = "sha256"),
    unique_m_sha256 = digest::digest(file = unique_m_path, algo = "sha256")
  )
}

#' Build canonical stoichiometry hash invariant to formula scaling (e.g., AB2 == A2B4)
compute_stoich_key <- function(elem_mat, digits = 4) {
  row_sums <- rowSums(elem_mat)
  row_sums[row_sums == 0] <- 1
  frac_mat <- round(elem_mat / row_sums, digits = digits)
  el_names <- colnames(frac_mat)
  
  apply(frac_mat, 1, function(r) {
    nz <- which(r > 0)
    if (length(nz) == 0) return("EMPTY")
    paste0(el_names[nz], ":", sprintf(paste0("%.", digits, "f"), r[nz]), collapse = "|")
  })
}

#' Load, validate alignment, audit leakage, and produce raw + deduplicated tables
ingest_and_audit_supercon <- function(raw_files) {
  train_dt <- data.table::fread(raw_files$train_path)
  unique_dt <- data.table::fread(raw_files$unique_m_path)
  
  # 1. Strict alignment assertions
  stopifnot(
    "Row mismatch between train.csv and unique_m.csv" = nrow(train_dt) == nrow(unique_dt),
    "critical_temp missing in train.csv" = "critical_temp" %in% names(train_dt),
    "critical_temp missing in unique_m.csv" = "critical_temp" %in% names(unique_dt),
    "material formula missing in unique_m.csv" = "material" %in% names(unique_dt)
  )
  
  max_tc_diff <- max(abs(train_dt$critical_temp - unique_dt$critical_temp))
  if (max_tc_diff > 1e-5) {
    stop("Critical alignment failure: train.csv and unique_m.csv Tc differ by ", max_tc_diff)
  }
  
  # 2. Identify 81 engineered features & 86 elemental composition columns
  descriptor_cols <- setdiff(names(train_dt), "critical_temp")
  element_cols <- setdiff(names(unique_dt), c("critical_temp", "material"))
  
  # Prefix elemental columns with el_ to prevent any namespace collisions
  elem_df <- as_tibble(unique_dt[, ..element_cols])
  elem_mat <- as.matrix(elem_df)
  colnames(elem_df) <- paste0("el_", element_cols)
  
  # 3. Compute exact descriptor hash & scale-invariant stoichiometry key
  desc_hash <- apply(train_dt[, ..descriptor_cols], 1, function(r) {
    digest::digest(round(as.numeric(r), 6), algo = "xxhash64")
  })
  stoich_key <- compute_stoich_key(elem_mat, digits = 4)
  
  fused <- bind_cols(
    tibble(
      row_id = seq_len(nrow(train_dt)),
      material = as.character(unique_dt$material),
      stoich_key = stoich_key,
      desc_hash = desc_hash,
      critical_temp = as.numeric(train_dt$critical_temp)
    ),
    as_tibble(train_dt[, ..descriptor_cols]),
    elem_df
  )
  
  # 4. Quantify leakage & irreducible experimental variance (aleatoric noise)
  n_total <- nrow(fused)
  n_unique_formula <- n_distinct(fused$material)
  n_unique_stoich <- n_distinct(fused$stoich_key)
  n_unique_desc <- n_distinct(fused$desc_hash)
  
  # Simulate how much a naive 80/20 random split leaks exact stoichiometry into test
  set.seed(42)
  test_idx <- sample.int(n_total, size = floor(0.2 * n_total))
  train_stoich <- unique(fused$stoich_key[-test_idx])
  naive_leakage_rate <- mean(fused$stoich_key[test_idx] %in% train_stoich)
  
  stoich_variance <- fused |>
    group_by(stoich_key) |>
    summarise(
      n_records = n(),
      tc_median = median(critical_temp),
      tc_mean = mean(critical_temp),
      tc_sd = if_else(n() > 1, sd(critical_temp), 0),
      tc_range = max(critical_temp) - min(critical_temp),
      .groups = "drop"
    )
  
  multi_meas <- stoich_variance |> filter(n_records > 1)
  
  audit_report <- tibble(
    metric = c(
      "Total raw records",
      "Distinct raw formula strings",
      "Distinct normalized stoichiometries (scale-invariant)",
      "Distinct 81-descriptor vectors",
      "Duplicate/variant records removed by stoichiometry grouping",
      "Naive 80/20 split stoichiometry leakage rate (%)",
      "Stoichiometries with >1 experimental Tc measurement",
      "Median intra-stoichiometry Tc SD (aleatoric noise, K)",
      "95th pct intra-stoichiometry Tc range (K)"
    ),
    value = c(
      n_total,
      n_unique_formula,
      n_unique_stoich,
      n_unique_desc,
      n_total - n_unique_stoich,
      round(100 * naive_leakage_rate, 2),
      nrow(multi_meas),
      round(median(multi_meas$tc_sd), 3),
      round(quantile(multi_meas$tc_range, 0.95), 2)
    )
  )
  
  # 5. Build leakage-free deduplicated modeling table (median Tc per normalized stoichiometry)
  # Retain representative descriptors + experimental uncertainty metadata
  clean_materials <- fused |>
    group_by(stoich_key) |>
    summarise(
      material = first(material),
      critical_temp = median(critical_temp),
      n_measurements = n(),
      tc_exp_sd = if_else(n() > 1, sd(critical_temp), 0),
      across(all_of(c(descriptor_cols, paste0("el_", element_cols))), median),
      .groups = "drop"
    )
  
  list(
    raw_fused = fused,
    clean_materials = clean_materials,
    audit_report = audit_report,
    descriptor_cols = descriptor_cols,
    element_cols = paste0("el_", element_cols),
    hashes = raw_files[c("train_sha256", "unique_m_sha256")]
  )
}

