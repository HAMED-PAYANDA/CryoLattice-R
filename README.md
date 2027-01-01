# CryoLattice-R

[![CI/CD](https://github.com/HAMED-PAYANDA/CryoLattice-R/actions/workflows/ci.yml/badge.svg)](https://github.com/HAMED-PAYANDA/CryoLattice-R/actions/workflows/ci.yml)
![R Version](https://img.shields.io/badge/R-4.6.2-276DC3?style=flat&logo=r&logoColor=white)
![Tidyverse](https://img.shields.io/badge/Tidyverse-2.0.0-1A162D?style=flat&logo=tidyverse&logoColor=white)
![tidymodels](https://img.shields.io/badge/Framework-tidymodels_1.5.0-0F4C3A?style=flat&logo=r&logoColor=white)
![LightGBM](https://img.shields.io/badge/Model-LightGBM_4.7.0-0f62fe?style=flat)
![XGBoost](https://img.shields.io/badge/Model-XGBoost_3.2.1-0466C8?style=flat)
![ranger](https://img.shields.io/badge/Ensemble-ranger_Random_Forest-013243?style=flat)
![Torch](https://img.shields.io/badge/Deep_Learning-torch_for_R_0.17.0-EE4C2C?style=flat&logo=pytorch&logoColor=white)
![Targets DAG](https://img.shields.io/badge/Pipeline-targets_DAG_1.12.1-1F8A65?style=flat)
![Conformal UQ](https://img.shields.io/badge/UQ-Mondrian_Conformal_%2B_PCA_OOD-6B46C1?style=flat)
![Serving](https://img.shields.io/badge/API_%26_UI-vetiver_%2F_Plumber_%2F_Shiny-0E7490?style=flat)
![Docker](https://img.shields.io/badge/Container-Docker-2496ED?style=flat&logo=docker&logoColor=white)
![Dataset](https://img.shields.io/badge/Dataset-UCI_SuperCon_464-ff69b4?style=flat)
![R Markdown](https://img.shields.io/badge/Report-R_Markdown_%2F_Quarto_%2F_LaTeX-008080?style=flat&logo=latex&logoColor=white)
![Hold-Out RMSE](https://img.shields.io/badge/Hold--Out_RMSE-13.74_K-brightgreen?style=flat)
![Hold-Out R2](https://img.shields.io/badge/Hold--Out_R%C2%B2-0.852-brightgreen?style=flat)
![Mondrian Coverage](https://img.shields.io/badge/Mondrian_90%25_Cov-87.9%25-success?style=flat)
![Tests](https://img.shields.io/badge/testthat-24_Passed-success?style=flat)
![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)
![Status](https://img.shields.io/badge/Status-Completed-success?style=flat)

## Overview

This project builds a reproducible, leakage-free **Superconductor Critical Temperature ($T_c$) Prediction & Uncertainty Screening** system in **R** using the **UCI / NIMS SuperCon dataset** ([UCI ML Repository, ID 464](https://archive.ics.uci.edu/dataset/464/superconductivty+data)). Rather than repeating optimistic random splits that leak doping series across folds (**36.95% stoichiometry leakage** across `21,263` raw records), **CryoLattice-R** orchestrates a deterministic 10-node `targets` DAG that deduplicates scale-invariant stoichiometries (`15,137` unique compositions), engineers $s/p/d/f$-orbital physics descriptors across five mutually exclusive superconductor families, and benchmarks **four distinct ML/DL paradigms**—`LightGBM`, `XGBoost`, `Ranger` Random Forest, and a native R **`torch` Residual Tabular MLP**—combined via `stacks` meta-learning. On the untouched chemical-system hold-out test set (`2,724` unseen elemental systems), the flagship **LightGBM** model achieves **`13.741 K` RMSE**, **`8.613 K` MAE**, and **`0.852` $R^2$**, guarded by **Mondrian Family-Conditional 90% Conformal Intervals**, **PCA Applicability Domain OOD alerting**, and **Exact TreeSHAP / DALEX ALE** physics explainability, all delivered via a versioned `vetiver`/`plumber` REST API, dark-emerald `bslib` Shiny workbench, and compiled PDF scientific report.

---

## 📊 Model Performance & Results

### 1. Leakage Audit & Aleatoric Experimental Noise (`21,263` Raw Records)

| Audit Metric | Verified Value |
| :--- | :---: |
| **Total raw UCI / NIMS SuperCon records** | `21,263` |
| **Distinct scale-invariant stoichiometries** | `15,137` |
| **Duplicate / synthesis-variant rows removed** | `6,126` |
| **Naive 80/20 split stoichiometry leakage rate** | **`36.95%`** |
| **Stoichiometries with >1 experimental $T_c$ measurement** | `2,435` |
| **Median intra-stoichiometry $T_c$ SD (aleatoric noise)** | `1.294 K` |
| **95th-percentile intra-stoichiometry $T_c$ spread** | `32.09 K` |

### 2. Three-Tier Validation Optimism-Gap Benchmark (Identical LightGBM Probe)

| Validation Regime | CV RMSE (K) | CV MAE (K) | CV $R^2$ | Engineering Interpretation |
| :--- | :---: | :---: | :---: | :--- |
| **A — Naive Random CV (Raw `21,263` rows)** | `9.357` | `5.59` | `0.925` | Inflated literature baseline (`36.95%` stoichiometry leakage) |
| **B — Chemical-System-Grouped CV (Clean)** | **`11.525`** | **`7.16`** | **`0.871`** | True unseen-chemical-system generalization (`+23.2%` RMSE jump) |
| **C — Leave-One-Family-Out (Zero-Shot)** | `36.972` | `25.80` | `0.195` | Cross-family extrapolation collapse (Cuprates: `50.68 K` RMSE) |

### 3. Untouched Chemical-System Hold-Out Leaderboard (`2,724` Unseen Elemental Systems)

| Model Family | Hold-Out RMSE (K) | Hold-Out MAE (K) | Hold-Out $R^2$ |
| :--- | :---: | :---: | :---: |
| **1. LightGBM (`bonsai`)** | **`13.741`** | **`8.613`** | **`0.8516`** |
| **2. `tidymodels` Stacked Ensemble (`stacks`)** | `13.748` | `8.657` | `0.8513` |
| **3. XGBoost (`xgboost`)** | `14.090` | `8.800` | `0.8446` |
| **4. 4-Family Ridge Meta-Stack (+ Torch ResMLP)** | `14.180` | `8.979` | `0.8426` |
| **5. Ranger Random Forest (`ranger`)** | `14.529` | `9.494` | `0.8344` |
| **6. Native R `torch` Residual Tabular MLP** | `19.515` | `11.814` | `0.7411` |

### 4. Global CV+ vs. Mondrian Family-Conditional 90% Conformal Calibration

| Superconductor Family | Hold-Out $n$ | Global CV+ Cov | Global CV+ Width | Mondrian Cov | Mondrian Width |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Cuprate** | `1,639` | `76.0%` *(under-covered)* | `35.6 K` | **`87.9%`** | `52.3 K` |
| **Iron-Based** | `65` | `90.8%` | `33.6 K` | **`83.1%`** | `25.7 K` |
| **Boride / Carbide / Nitride** | `79` | `98.7%` | `26.8 K` | **`87.3%`** | **`13.9 K`** |
| **Other Oxide** | `26` | `92.3%` | `27.2 K` | **`88.5%`** | `20.6 K` |
| **Metallic Alloy / Intermetallic** | `915` | `99.7%` *(over-wide)* | `23.3 K` | **`88.3%`** | **`8.1 K`** *(~3x tighter)* |

* **Top High-Confidence LN2 Screening:** Every top-10 in-domain candidate ($\hat{T}_{c,\text{low}} \ge 77\text{ K}$ at 90% confidence, AD < 90%) identified on the untouched hold-out set is a verified mercury-cuprate (`Hg-Ba-Ca-Cu-O`, true $T_c$ `94-135.8 K`) with **100% LN2-regime precision** ($T_c \ge 94\text{ K} > 77\text{ K}$) and **94.3% empirical coverage** across all 283 screened high $T_c$ candidates.
* **Physics-Validated TreeSHAP:** Engineered orbital descriptor `phys_s_block_frac` ranks **#3 globally** (`2.06 K` mean $|\text{SHAP}|$), immediately following `el_Cu` (`10.2 K`) and `range_ThermalConductivity` (`3.17 K`).

---

## 🖼️ Visual Proof & Diagnostic Charts

### 1. Deterministic 10-Node `targets` Pipeline DAG (`targets::tar_visnetwork()`)
*End-to-end dependency graph verified via `targets::tar_manifest()`, linking raw UCI ingestion (`raw_files`) through grouped validation (`regimes`), 4-family ensemble stacking (`ensemble`), conformal UQ/OOD calibration (`uq_ad`), and physics XAI (`xai_res`) into versioned serving artifacts (`serving_artifacts`).*

![CryoLattice-R Targets DAG](demo1.png)

### 2. Heteroscedastic Conformal Uncertainty: Global CV+ vs. Mondrian Family Calibration
*Side-by-side hold-out audit proving how Mondrian family-conditional calibration lifts Cuprate coverage from `76.0%` to `87.9%` (dashed gold = `90%` target) while tightening Metallic Alloy prediction intervals nearly 3x (`23.3 K` down to `8.1 K`).*

![Global CV+ vs Mondrian Conformal Coverage and Sharpness](demo2.png)

---

## 🏗️ Architecture & Modeling Pipeline

`CryoLattice-R` executes every modeling, conformal calibration, and explainability stage inside a deterministic 10-node `targets` DAG—blocking composition leakage before training and emitting physics attributions alongside versioned inference artifacts.

```mermaid
flowchart LR
    UCI["📦 UCI / NIMS SuperCon<br/>train.csv + unique_m.csv<br/>21,263 Rows · SHA-256"]

    subgraph SG1["Ingestion & Chemistry"]
        ING["🔍 Leakage & Dedup Audit<br/>01_ingest_audit.R<br/>15,137 Stoich · 37.0% Leak"]
        TAX["⚛️ Orbital Physics & Taxonomy<br/>02_chemistry_taxonomy.R<br/>s/p/d/f Blocks · 5 Families"]
        ING -->|Normalized Keys| TAX
    end

    subgraph SG2["Leakage-Free Modeling & Guardrails"]
        VAL["🛡️ Three-Tier Validation<br/>03_validation_splits.R<br/>Random · Chemsys · LOFO"]
        ENS["🧠 4-Family Ensemble<br/>04_models_stack.R<br/>LGB · XGB · Ranger · Torch"]
        UQ["📐 Mondrian 90% Conformal<br/>+ PCA OOD Guard<br/>05_conformal_ad.R"]
        VAL -->|Grouped CV| ENS
        ENS -->|OOF Calibration| UQ
    end

    subgraph SG3["Audit & Physics XAI"]
        XAI["🔬 Explainability & Gap Audit<br/>06_physics_xai.R<br/>TreeSHAP (K) · DALEX ALE"]
    end

    subgraph SG4["Versioned Serving & Delivery"]
        VET["📌 Versioned Bundle<br/>07_deploy_vetiver.R<br/>vetiver Pin + RDS"]
        API["🚀 Plumber REST API<br/>api/plumber.R :8000<br/>/predict · /screen_formula"]
        UI["📊 Screening Workbench<br/>app/app.R (bslib Shiny)<br/>+ PDF / Quarto Report"]
        VET -->|REST JSON| API
        VET -->|Interactive UI| UI
    end

    UCI -->|Verified Raw Data| ING
    TAX -->|Chemsys Splits| VAL
    TAX -.->|LOFO + SHAP/ALE| XAI
    UQ -->|Guarded Model| VET
    XAI -.->|SHAP + Gap Tables| VET

    style UCI fill:#1D4ED8,stroke:#60A5FA,stroke-width:1.5px,color:#FFFFFF
    style ING fill:#6D28D9,stroke:#A78BFA,stroke-width:1.5px,color:#FFFFFF
    style TAX fill:#0E7490,stroke:#22D3EE,stroke-width:1.5px,color:#FFFFFF
    style VAL fill:#B45309,stroke:#FBBF24,stroke-width:1.5px,color:#FFFFFF
    style ENS fill:#C2410C,stroke:#FB923C,stroke-width:1.5px,color:#FFFFFF
    style UQ  fill:#B91C1C,stroke:#F87171,stroke-width:1.5px,color:#FFFFFF
    style XAI fill:#7E22CE,stroke:#C084FC,stroke-width:1.5px,color:#FFFFFF
    style VET fill:#1E40AF,stroke:#60A5FA,stroke-width:1.5px,color:#FFFFFF
    style API fill:#047857,stroke:#34D399,stroke-width:1.5px,color:#FFFFFF
    style UI  fill:#0F766E,stroke:#2DD4BF,stroke-width:1.5px,color:#FFFFFF

    style SG1 fill:none,stroke:#38BDF8,stroke-width:1.5px,stroke-dasharray:5 5,color:#38BDF8
    style SG2 fill:none,stroke:#F59E0B,stroke-width:1.5px,stroke-dasharray:5 5,color:#F59E0B
    style SG3 fill:none,stroke:#A855F7,stroke-width:1.5px,stroke-dasharray:5 5,color:#A855F7
    style SG4 fill:none,stroke:#10B981,stroke-width:1.5px,stroke-dasharray:5 5,color:#10B981
```

---

## ✨ Key Features

1. **Zero-Credential Auto-Download & Cryptographic Verification:** Fetches `train.csv` and `unique_m.csv` directly from the UCI ML Repository (`ID 464`), logs SHA-256 checksums, and fuses thermodynamic descriptors with elemental stoichiometry automatically.
2. **Scale-Invariant Stoichiometry Deduplication & Noise Audit:** Removes `6,126` redundant or scaled-formula variants before splitting and quantifies irreducible experimental $T_c$ spread (`32.09 K` 95th-percentile spread across `2,435` multi-measurement compositions).
3. **Three-Tier Generalization Stress Test:** Contrasts Naive Random CV (`9.357 K`), Chemical-System-Grouped CV (`11.525 K`), and Leave-One-Family-Out zero-shot extrapolation (`36.972 K`) to expose literature optimism bias.
4. **Four Heterogeneous ML/DL Paradigms:** Benchmarks `LightGBM` (`bonsai`), `XGBoost`, `Ranger` Random Forest, and a native R **`torch` Residual Tabular MLP** (`nn_module`) unified via `stacks` and ridge meta-stacking.
5. **Mondrian Conformal UQ & PCA Applicability Domain:** Solves cross-family heteroscedasticity (`87.9%` Cuprate coverage vs. `76.0%` global CV+; `8.1 K` Metallic Alloy width) while flagging out-of-distribution compositions (`AD >= 90%`).
6. **Multicollinearity-Aware Physics Explainability:** Pairs exact `treeshap` attributions (in Kelvin) with family-grouped `DALEX` Accumulated Local Effects (ALE) curves designed for correlated atomic descriptors.
7. **Full Production Delivery & Reproducible Reporting:** Ships a `bundle`-safe `vetiver` model pin, 4-endpoint `plumber` REST API, `Dockerfile`, dark-emerald `bslib` Shiny workbench, and both R Markdown PDF (`reports/cryolattice_report.pdf`) and Quarto HTML reports.
8. **Automated Enterprise CI/CD:** GitHub Actions (`.github/workflows/ci.yml`) validates R syntax, `renv.lock` JSON integrity, `Dockerfile` Hadolint rules, the 10-node `targets` DAG manifest, and the `testthat` verification suite on every push.

---

## 🧰 Core Tech Stack

| Category | Technology / Tool | Version |
| :--- | :--- | :--- |
| **Language & Environment** | R, `renv` | `R 4.6.2`, `renv.lock` |
| **Workflow Orchestration** | `targets`, `tarchetypes` | `targets 1.12.1`, `tarchetypes 0.14.2` |
| **Data Wrangling & Viz** | `tidyverse`, `data.table`, `ggplot2`, `patchwork`, `scales` | `tidyverse 2.0.0` |
| **ML & Deep Learning** | `tidymodels`, `bonsai`, `lightgbm`, `xgboost`, `ranger`, `stacks`, `torch` | `tidymodels 1.5.0`, `lightgbm 4.7.0`, `xgboost 3.2.1.1`, `ranger 0.18.0`, `torch 0.17.0` |
| **Conformal UQ, OOD & XAI** | `probably`, `applicable`, `treeshap`, `DALEX` | `probably 1.2.0`, `applicable 0.2.1`, `treeshap 0.4.0`, `DALEX 2.5.4` |
| **MLOps, API & UI** | `vetiver`, `pins`, `bundle`, `plumber`, `shiny`, `bslib` | `vetiver 0.2.8`, `plumber 1.3.3`, `pins 1.4.2` |
| **Reporting & Typesetting** | `rmarkdown`, `knitr`, `Quarto`, LaTeX (`tinytex`/`pdflatex`) | CRAN Latest |
| **DevOps & CI/CD** | Docker (`Dockerfile`), GitHub Actions (`.github/workflows/ci.yml`), `testthat` | 24 Unit Tests |

---

## 📂 Repository Structure

```text
CryoLattice-R/
├── .github/
│   └── workflows/
│       └── ci.yml                       # GitHub Actions CI/CD (lint, DAG, tests, Docker)
├── .gitignore                           # Excludes raw UCI CSVs, _targets/, renv/library/ & binary pins
├── .Rprofile                            # Auto-activates renv isolated environment
├── CryoLattice-R.Rproj                  # RStudio Project configuration
├── Dockerfile                           # Containerized Plumber REST API image
├── LICENSE                              # MIT License
├── README.md                            # Project documentation, benchmarks & visual proof
├── _targets.R                           # Deterministic 10-node targets DAG
├── renv.lock                            # Locked reproducible R 4.6.2 environment
├── demo1.png                            # Deterministic 10-node targets DAG visual proof
├── demo2.png                            # Global CV+ vs. Mondrian 90% conformal audit chart
├── R/
│   ├── 01_ingest_audit.R                # UCI auto-fetch, SHA-256 verification & leakage audit
│   ├── 02_chemistry_taxonomy.R          # s/p/d/f orbital fractions & 5-family taxonomy
│   ├── 03_validation_splits.R           # Random, Chemsys-Grouped, LOFO splits & recipes
│   ├── 04_models_stack.R                # Optimism gap + LightGBM/XGB/Ranger/Torch stack
│   ├── 05_conformal_ad.R                # Global CV+, Mondrian conformal & PCA AD OOD
│   ├── 06_physics_xai.R                 # Exact TreeSHAP (K) & DALEX ALE profiles
│   └── 07_deploy_vetiver.R              # Versioned vetiver pin & cross-session bundle
├── api/
│   └── plumber.R                        # REST API (/health, /metrics, /predict, /screen_formula)
├── app/
│   └── app.R                            # Dark-emerald bslib Shiny Screening Workbench
├── reports/
│   ├── cryolattice_report.Rmd           # Reproducible R Markdown source for PDF report
│   ├── cryolattice_report.pdf           # Compiled 6-page PDF technical & scientific report
│   └── scientific_report.qmd            # Quarto HTML scientific manuscript source
└── tests/
    └── testthat/
        ├── test-ingest_audit.R          # Ingestion, stoichiometry & noise invariants
        ├── test-validation_leakage.R    # Zero-overlap chemical-system split checks
        └── test-conformal_ad_xai.R      # Conformal coverage, AD bounds & SHAP/ALE checks
```

*(Note: Raw UCI `.csv` archives, `_targets/` cache, and local `.rds` model pins are intentionally excluded via `.gitignore`; running `targets::tar_make()` downloads and reconstructs every artifact deterministically.)*

---

## 💻 Local Setup & Execution

1. **Clone the repository**
```bash
git clone https://github.com/HAMED-PAYANDA/CryoLattice-R.git
cd CryoLattice-R
```

2. **Open the project in RStudio & restore the locked environment**
Double-click `CryoLattice-R.Rproj`, then restore exact package versions and the `torch` C++ backend:
```r
renv::restore()
torch::install_torch()
```

3. **Execute the complete reproducible `targets` DAG & test suite**
```r
targets::tar_make()
targets::tar_visnetwork(targets_only = TRUE)
testthat::test_dir("tests/testthat")
```

4. **Launch the interactive Shiny Workbench or Plumber REST API**
```r
# Interactive Candidate Screening Workbench
shiny::runApp("app")

# Production REST API with OpenAPI docs at http://localhost:8000/__docs__/
plumber::pr("api/plumber.R") |> plumber::pr_run(port = 8000)
```

5. **Compile the PDF or Quarto scientific report (optional)**
```r
# R Markdown PDF manuscript -> reports/cryolattice_report.pdf
rmarkdown::render("reports/cryolattice_report.Rmd", output_dir = "reports")
```
```bash
# Quarto HTML manuscript -> reports/scientific_report.html
quarto render reports/scientific_report.qmd
```

---

## 📄 Scientific Report & Citation

* **Compiled PDF Manuscript:** [`reports/cryolattice_report.pdf`](reports/cryolattice_report.pdf)
* **Reproducible R Markdown Source:** [`reports/cryolattice_report.Rmd`](reports/cryolattice_report.Rmd)
* **Quarto HTML Source:** [`reports/scientific_report.qmd`](reports/scientific_report.qmd)
* **Data Attribution:** Derived from the **UCI Machine Learning Repository — Superconductivty Data (ID: 464)** (Kam Hamidieh, 2018; originally sourced from Japan's NIMS SuperCon database).

---

## 📄 License

This project is licensed under the MIT License — see the [LICENSE](LICENSE) file for details.

---

## 👤 Author

**Hamed Payanda**
* **GitHub:** [@HAMED-PAYANDA](https://github.com/HAMED-PAYANDA)
* Full-Stack Software Engineer & AI Developer — building scalable back-end architectures, reproducible ML pipelines, and production-ready AI systems.

