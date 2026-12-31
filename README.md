# CryoLattice-R

![R](https://img.shields.io/badge/R-4.6.2-0F4C3A?style=flat-square&logo=r&logoColor=E5ECE9)
![tidymodels](https://img.shields.io/badge/tidymodels-1.5.0-1B6B4F?style=flat-square)
![torch](https://img.shields.io/badge/torch_for_R-0.17.0-2C3539?style=flat-square)
![targets](https://img.shields.io/badge/targets_DAG-1.12.1-0F4C3A?style=flat-square)
![renv](https://img.shields.io/badge/renv-Reproducible-4A5A54?style=flat-square)
![Tests](https://img.shields.io/badge/testthat-24%20Passed-1F8A65?style=flat-square)

**Leakage-Free Superconductor Critical Temperature ($T_c$) Prediction, Mondrian Conformal Uncertainty Quantification, and Out-of-Distribution Screening in R.**

`CryoLattice-R` is an enterprise-grade materials informatics system built on the UCI / NIMS SuperCon dataset (`21,263` superconductors across `train.csv` and `unique_m.csv`). Rather than repeating optimistic random splits and uncalibrated point predictions, it orchestrates a deterministic `targets` DAG that audits composition leakage, benchmarks zero-shot family extrapolation, calibrates heteroscedastic conformal intervals, and serves predictions through a versioned `vetiver`/`plumber` REST API and interactive `bslib` Shiny workbench.

---

## System Architecture

```mermaid
flowchart LR
    classDef ingest fill:#0B3D2E,stroke:#9BA8A3,stroke-width:1.5px,color:#E5ECE9
    classDef core fill:#162420,stroke:#1F8A65,stroke-width:1.5px,color:#E5ECE9
    classDef guard fill:#1E2A24,stroke:#D4AF37,stroke-width:1.5px,color:#E5ECE9
    classDef serve fill:#242E2B,stroke:#C0C8CE,stroke-width:1.5px,color:#E5ECE9

    A["UCI SuperCon Archive<br/>train.csv + unique_m.csv<br/>(21,263 rows · SHA-256)"]:::ingest
    B["01_ingest_audit.R<br/>Scale-Invariant Stoich Key<br/>(15,137 unique · 37.0% leak audit)"]:::ingest
    C["02_chemistry_taxonomy.R<br/>Orbital Blocks (s/p/d/f)<br/>& 5 Physical Families"]:::core
    D["03_validation_splits.R<br/>Regime A Random · Regime B Chemsys<br/>Regime C LOFO Zero-Shot"]:::core
    E["04_models_stack.R<br/>LightGBM · XGBoost · Ranger<br/>Native R Torch ResMLP · Stacks"]:::core
    F["05_conformal_ad.R<br/>Global CV+ & Mondrian 90% PI<br/>PCA Applicability Domain OOD"]:::guard
    G["06_physics_xai.R<br/>Exact TreeSHAP (Kelvin)<br/>& DALEX ALE Profiles"]:::guard
    H["07_deploy_vetiver.R<br/>Versioned vetiver Pin<br/>+ Cross-Session Bundle"]:::serve
    I["api/plumber.R<br/>REST /health /metrics<br/>/predict /screen_formula"]:::serve
    J["app/app.R & Quarto<br/>bslib Shiny Workbench<br/>+ Scientific Manuscript"]:::serve

    A --> B --> C --> D --> E
    E --> F
    E --> G
    F --> H
    G --> H
    H --> I
    H --> J
```

---

## Verified Scientific Findings

### 1. Leakage Audit & Irreducible Experimental Noise

| Audit Metric | Verified Value |
|---|---:|
| Total raw UCI / NIMS SuperCon records | **21,263** |
| Distinct scale-invariant stoichiometries | **15,137** |
| Duplicate / synthesis-variant rows removed | **6,126** |
| **Naive 80/20 split stoichiometry leakage rate** | **37.0%** |
| Stoichiometries with $>1$ experimental $T_c$ measurement | **2,435** |
| Median intra-stoichiometry $T_c$ SD (aleatoric noise) | **1.29 K** |
| 95th-percentile intra-stoichiometry $T_c$ spread (aleatoric noise) | **32.1 K** |

### 2. Three-Tier Optimism-Gap Benchmark (Identical LightGBM Probe)

| Validation Regime | RMSE (K) | MAE (K) | $R^2$ | Engineering Interpretation |
|---|---:|---:|---:|---|
| **A — Naive Random CV (Raw 21,263 rows)** | 9.36 | 5.59 | 0.925 | Inflated literature baseline (37.0% stoichiometry leakage) |
| **B — Chemical-System-Grouped CV (Clean)** | 11.50 | 7.16 | 0.871 | True unseen-chemical-system generalization (+22.9% RMSE jump) |
| **C — Leave-One-Family-Out (Zero-Shot)** | 37.00 | 25.80 | 0.195 | Cross-family extrapolation collapse (Cuprates: 50.7 K RMSE) |

### 3. Untouched Chemical-System Holdout Leaderboard (Zero Shared Elemental Systems)

| Model Family | Holdout RMSE (K) | Holdout MAE (K) | Holdout $R^2$ |
|---|---:|---:|---:|
| **LightGBM (`bonsai`)** | **13.7** | **8.61** | **0.852** |
| **`tidymodels` Stacked Ensemble (`stacks`)** | **13.7** | 8.66 | 0.851 |
| **XGBoost** | 14.1 | 8.80 | 0.845 |
| **4-Family Ridge Meta-Stack (+ Torch ResMLP)** | 14.2 | 8.98 | 0.843 |
| **Ranger Random Forest** | 14.5 | 9.49 | 0.834 |
| **Native R `torch` Residual Tabular MLP** | 19.5 | 11.80 | 0.741 |

### 4. Global CV+ vs. Mondrian Family-Conditional 90% Conformal Calibration

| Superconductor Family | Holdout $n$ | Global CV+ Coverage | Global CV+ Width | Mondrian Coverage | Mondrian Width |
|---|---:|---:|---:|---:|---:|
| **Cuprate** | 1,639 | 76.0% *(under-covered)* | 35.6 K | **87.9%** | 52.3 K |
| **Iron-Based** | 65 | 90.8% | 33.6 K | **83.1%** | 25.7 K |
| **Boride / Carbide / Nitride** | 79 | 98.7% | 26.8 K | **87.3%** | **13.9 K** |
| **Other Oxide** | 26 | 92.3% | 27.2 K | **88.5%** | 20.6 K |
| **Metallic Alloy / Intermetallic** | 915 | 99.7% *(over-wide)* | 23.3 K | **88.3%** | **8.1 K** *(~3x tighter)* |

* **Top High-Confidence LN2 Screening:** Every top-10 in-domain candidate ($\hat{T}_{c,\text{low}} \ge 77\text{ K}$ at 90% confidence, AD < 90%) identified on the untouched holdout set is a verified mercury-cuprate (`Hg-Ba-Ca-Cu-O`, true $T_c$ `94-136 K`) with **100% LN2-regime precision** ($T_c \ge 94\text{ K} > 77\text{ K}$) and **94.3% empirical coverage** across all 283 screened high $T_c$ candidates.
* **Physics-Validated TreeSHAP:** Engineered orbital descriptor `phys_s_block_frac` ranks **#3 globally** (`2.06 K` mean $|\text{SHAP}|$), immediately following `el_Cu` (`10.2 K`) and `range_ThermalConductivity` (`3.17 K`).

---

## Repository Structure

```text
CryoLattice-R/
├── _targets.R                       # Deterministic 10-node targets DAG
├── renv.lock                        # Locked reproducible R 4.6.2 environment
├── Dockerfile                       # Containerized Plumber API deployment
├── R/
│   ├── 01_ingest_audit.R            # UCI fetch, SHA-256 verification, leakage audit
│   ├── 02_chemistry_taxonomy.R      # s/p/d/f orbital fractions & 5-family taxonomy
│   ├── 03_validation_splits.R       # Random, Chemsys-Grouped, LOFO splits & recipes
│   ├── 04_models_stack.R            # Optimism gap + LightGBM/XGB/Ranger/Torch stack
│   ├── 05_conformal_ad.R            # Global CV+, Mondrian conformal & PCA AD OOD
│   ├── 06_physics_xai.R             # Exact TreeSHAP & DALEX ALE profiles
│   └── 07_deploy_vetiver.R          # Versioned vetiver pin & cross-session bundle
├── api/plumber.R                    # REST endpoints (/health, /metrics, /predict, /screen_formula)
├── app/app.R                        # Dark-emerald bslib Shiny Candidate Workbench
├── reports/scientific_report.qmd    # Auto-compiled Quarto scientific manuscript
└── tests/testthat/                  # 24 unit tests for leakage, conformal & XAI invariants
```

---

## Quickstart

```r
# 1. Restore exact locked R environment
renv::restore()
torch::install_torch()

# 2. Execute the complete reproducible DAG pipeline
targets::tar_make()
targets::tar_visnetwork(targets_only = TRUE)

# 3. Run the automated verification suite (24 invariants)
testthat::test_dir("tests/testthat")

# 4. Launch the interactive Shiny Candidate Screening Workbench
shiny::runApp("app")

# 5. Serve the production Plumber REST API on http://localhost:8000/__docs__/
plumber::pr("api/plumber.R") |> plumber::pr_run(port = 8000)
```

Render the scientific manuscript:

```bash
quarto render reports/scientific_report.qmd
```

---

## Citation & Data Attribution

Dataset derived from the **UCI Machine Learning Repository — Superconductivty Data (ID: 464)** (Kam Hamidieh, 2018; originally sourced from Japan's NIMS SuperCon database).

