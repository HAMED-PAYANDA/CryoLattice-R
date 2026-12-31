# CryoLattice-R

**Leakage-Free Superconductor Critical Temperature ($T_c$) Prediction, Conformal Uncertainty Quantification, and Out-of-Distribution Screening in R.**

`CryoLattice-R` is an end-to-end materials informatics pipeline built on the UCI / NIMS SuperCon dataset (21,263 superconductors). Rather than relying on optimistic random splits and uncalibrated point predictions, it fuses thermodynamic descriptors (`train.csv`) with stoichiometric composition data (`unique_m.csv`) inside a reproducible `targets` DAG to deliver:

- **Leakage-Controlled Benchmarking:** Direct comparison of Random, Formula-Grouped, and Leave-One-Family-Out (Cuprate / Fe-based / Conventional) generalization.
- **Heterogeneous Stacking:** `tidymodels` + `stacks` ensemble combining `LightGBM`, `XGBoost`, `Ranger`, and `torch` neural networks.
- **Guaranteed Uncertainty Intervals:** Distribution-free Conformal Prediction (`probably`) paired with Applicability Domain OOD scoring (`applicable`).
- **Physics-Aware Explainability:** Family-stratified TreeSHAP interactions and Accumulated Local Effects (ALE) designed for highly collinear atomic descriptors.
- **Production Deployment:** Versioned `vetiver` / `plumber` REST API, `Quarto` scientific report, and interactive `Shiny` screening dashboard.
