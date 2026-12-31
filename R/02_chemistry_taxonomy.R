# R/02_chemistry_taxonomy.R
# Physics-aware stoichiometric descriptors & canonical superconductor family taxonomy.

suppressPackageStartupMessages({
  library(dplyr)
  library(tibble)
})

#' Classify superconductors into canonical physical families & engineer orbital features
add_physics_features_and_taxonomy <- function(df, element_cols) {
  # Helper to safely pull an element column (returns 0 if absent)
  get_el <- function(sym) {
    col_name <- paste0("el_", sym)
    if (col_name %in% names(df)) df[[col_name]] else rep(0, nrow(df))
  }
  
  # Helper to sum a vector of element symbols
  sum_block <- function(syms) {
    cols <- intersect(paste0("el_", syms), names(df))
    if (length(cols) == 0) return(rep(0, nrow(df)))
    rowSums(as.matrix(df[, cols, drop = FALSE]))
  }
  
  # Periodic table electronic orbital blocks (up to Z = 86 Rn)
  s_block <- c("H", "He", "Li", "Be", "Na", "Mg", "K", "Ca", "Rb", "Sr", "Cs", "Ba")
  p_block <- c(
    "B", "C", "N", "O", "F", "Ne", "Al", "Si", "P", "S", "Cl", "Ar",
    "Ga", "Ge", "As", "Se", "Br", "Kr", "In", "Sn", "Sb", "Te", "I", "Xe",
    "Tl", "Pb", "Bi", "Po", "At", "Rn"
  )
  d_block <- c(
    "Sc", "Ti", "V", "Cr", "Mn", "Fe", "Co", "Ni", "Cu", "Zn",
    "Y", "Zr", "Nb", "Mo", "Tc", "Ru", "Rh", "Pd", "Ag", "Cd",
    "Hf", "Ta", "W", "Re", "Os", "Ir", "Pt", "Au", "Hg"
  )
  f_block <- c(
    "La", "Ce", "Pr", "Nd", "Pm", "Sm", "Eu", "Gd", "Tb", "Dy",
    "Ho", "Er", "Tm", "Yb", "Lu"
  )
  pnictogen_chalcogen <- c("P", "As", "Sb", "S", "Se", "Te")
  light_covalent <- c("B", "C", "N")
  
  elem_mat <- as.matrix(df[, element_cols, drop = FALSE])
  total_atoms <- pmax(rowSums(elem_mat), 1e-9)
  frac_mat <- elem_mat / total_atoms
  
  # Compositional Shannon entropy: -sum(p * log(p))
  shannon_ent <- apply(frac_mat, 1, function(p) {
    p_nz <- p[p > 0]
    -sum(p_nz * log(p_nz))
  })
  
  # Key elemental counts
  n_Cu <- get_el("Cu")
  n_O  <- get_el("O")
  n_Fe <- get_el("Fe")
  n_pnict_chalc <- sum_block(pnictogen_chalcogen)
  n_bcn <- sum_block(light_covalent)
  
  # Mutually exclusive physical family taxonomy for LOFO generalization tests
  material_family <- case_when(
    n_Cu > 0 & n_O > 0 ~ "Cuprate",
    n_Fe > 0 & n_pnict_chalc > 0 ~ "Iron_Based",
    n_O > 0 ~ "Other_Oxide",
    n_bcn > 0 ~ "Boride_Carbide_Nitride",
    TRUE ~ "Metallic_Alloy_Intermetallic"
  )
  
  df |>
    mutate(
      material_family = factor(
        material_family,
        levels = c(
          "Cuprate",
          "Iron_Based",
          "Boride_Carbide_Nitride",
          "Other_Oxide",
          "Metallic_Alloy_Intermetallic"
        )
      ),
      phys_total_atoms = total_atoms,
      phys_s_block_frac = sum_block(s_block) / total_atoms,
      phys_p_block_frac = sum_block(p_block) / total_atoms,
      phys_d_block_frac = sum_block(d_block) / total_atoms,
      phys_f_block_frac = sum_block(f_block) / total_atoms,
      phys_O_frac = n_O / total_atoms,
      phys_Cu_frac = n_Cu / total_atoms,
      phys_Fe_frac = n_Fe / total_atoms,
      phys_pnict_chalc_frac = n_pnict_chalc / total_atoms,
      phys_stoich_entropy = shannon_ent,
      phys_is_oxide = as.integer(n_O > 0),
      phys_is_ln2_regime = as.integer(critical_temp >= 77)
    )
}

#' Summarize superconductor family distribution & Tc statistics
summarize_taxonomy <- function(df) {
  df |>
    group_by(material_family) |>
    summarise(
      n_materials = n(),
      share_pct = round(100 * n() / nrow(df), 1),
      tc_median_K = round(median(critical_temp), 2),
      tc_iqr_K = round(IQR(critical_temp), 2),
      tc_max_K = round(max(critical_temp), 2),
      pct_above_LN2_77K = round(100 * mean(critical_temp >= 77), 1),
      .groups = "drop"
    )
}
