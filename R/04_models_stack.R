# R/04_models_stack.R
# Optimism-gap benchmark + heterogeneous 4-family ensemble (LightGBM, XGBoost, Ranger, Torch ResMLP).

suppressPackageStartupMessages({
  library(dplyr)
  library(tibble)
  library(purrr)
  library(tidymodels)
  library(bonsai)
  library(stacks)
  library(glmnet)
  library(torch)
})

#' Fast identical LightGBM probe across all 3 regimes to quantify the Optimism Gap
run_optimism_gap_benchmark <- function(regimes, n_cores = max(1L, parallel::detectCores() - 1L)) {
  probe_spec <- parsnip::boost_tree(
    trees = 500,
    tree_depth = 8,
    learn_rate = 0.05,
    min_n = 15, mtry = 0.7
  ) |>
    parsnip::set_engine("lightgbm", counts = FALSE, num_threads = n_cores, verbose = -1) |>
    parsnip::set_mode("regression")
  
  metrics_fn <- yardstick::metric_set(yardstick::rmse, yardstick::mae, yardstick::rsq)
  
  eval_regime <- function(resamples, ref_df, label) {
    message("[Benchmark] Evaluating: ", label)
    wf <- workflows::workflow() |>
      workflows::add_recipe(build_tree_recipe(ref_df)) |>
      workflows::add_model(probe_spec)
    
    res <- tune::fit_resamples(
      wf,
      resamples = resamples,
      metrics = metrics_fn,
      control = tune::control_resamples(save_pred = TRUE)
    )
    
    preds <- tune::collect_predictions(res) |>
      mutate(.pred = pmax(.pred, 0))
    
    summary_tbl <- metrics_fn(preds, truth = critical_temp, estimate = .pred) |>
      select(.metric, .estimate) |>
      tidyr::pivot_wider(names_from = .metric, values_from = .estimate) |>
      mutate(regime = label, .before = 1)
    
    list(summary = summary_tbl, predictions = preds, resamples_res = res)
  }
  
  # Use matching 81 descriptors + elemental columns for Regime A so all regimes are comparable
  res_a <- eval_regime(regimes$regime_a_naive, regimes$regime_a_naive$splits[[1]]$data, "A_Naive_Random_CV_Raw")
  res_b <- eval_regime(regimes$regime_b_grouped, regimes$train_data, "B_Chemsys_Grouped_CV_Clean")
  res_c <- eval_regime(regimes$regime_c_lofo, regimes$enriched_clean, "C_Leave_One_Family_Out_ZeroShot")
  
  # Per-family LOFO breakdown (reveals which physics families fail zero-shot extrapolation)
  lofo_by_family <- res_c$predictions |>
    left_join(
      regimes$enriched_clean |> mutate(.row = row_number()) |> select(.row, material_family),
      by = ".row"
    ) |>
    group_by(material_family) |>
    summarise(
      n = n(),
      rmse_K = round(yardstick::rmse_vec(critical_temp, .pred), 2),
      mae_K  = round(yardstick::mae_vec(critical_temp, .pred), 2),
      rsq    = round(yardstick::rsq_vec(critical_temp, .pred), 3),
      .groups = "drop"
    )
  
  list(
    optimism_gap_table = bind_rows(res_a$summary, res_b$summary, res_c$summary) |>
      mutate(across(where(is.numeric), ~ round(.x, 3))),
    lofo_by_family = lofo_by_family
  )
}

#' Native R torch Residual Tabular MLP with LayerNorm, SiLU, Dropout & Huber Loss
cryo_resmlp_module <- torch::nn_module(
  "CryoResMLP",
  initialize = function(in_features, hidden_dim = 256, dropout = 0.15) {
    self$in_proj <- torch::nn_linear(in_features, hidden_dim)
    self$norm1   <- torch::nn_layer_norm(hidden_dim)
    self$fc1a    <- torch::nn_linear(hidden_dim, hidden_dim)
    self$fc1b    <- torch::nn_linear(hidden_dim, hidden_dim)
    self$norm2   <- torch::nn_layer_norm(hidden_dim)
    self$fc2a    <- torch::nn_linear(hidden_dim, hidden_dim)
    self$fc2b    <- torch::nn_linear(hidden_dim, hidden_dim)
    self$drop    <- torch::nn_dropout(dropout)
    self$head_n  <- torch::nn_layer_norm(hidden_dim)
    self$head    <- torch::nn_linear(hidden_dim, 1)
  },
  forward = function(x) {
    h <- self$in_proj(x)
    # Residual Block 1
    r1 <- self$fc1b(self$drop(torch::nnf_silu(self$fc1a(self$norm1(h)))))
    h  <- h + r1
    # Residual Block 2
    r2 <- self$fc2b(self$drop(torch::nnf_silu(self$fc2a(self$norm2(h)))))
    h  <- h + r2
    self$head(self$head_n(h))$squeeze(2)
  }
)

#' Fit Torch ResMLP on one fold or full training set with strictly fold-local preprocessing
fit_predict_torch_resmlp <- function(train_df, eval_df, epochs = 30L, batch_size = 256L,
                                     lr = 1.5e-3, hidden_dim = 256L, seed = 2026L) {
  torch::torch_manual_seed(seed)
  set.seed(seed)
  
  nn_rec <- recipes::prep(build_nn_recipe(train_df), training = train_df, verbose = FALSE)
  x_tr_df <- recipes::bake(nn_rec, new_data = train_df, recipes::all_predictors())
  x_ev_df <- recipes::bake(nn_rec, new_data = eval_df,  recipes::all_predictors())
  
  x_tr <- torch::torch_tensor(as.matrix(x_tr_df), dtype = torch::torch_float())
  y_tr <- torch::torch_tensor(as.numeric(train_df$critical_temp), dtype = torch::torch_float())
  x_ev <- torch::torch_tensor(as.matrix(x_ev_df), dtype = torch::torch_float())
  
  model <- cryo_resmlp_module(in_features = ncol(x_tr_df), hidden_dim = hidden_dim)
  opt   <- torch::optim_adamw(model$parameters, lr = lr, weight_decay = 1e-4)
  sched <- torch::lr_cosine_annealing(opt, T_max = epochs)
  
  n_obs <- nrow(x_tr_df)
  model$train()
  for (ep in seq_len(epochs)) {
    perm <- sample.int(n_obs)
    starts <- seq.int(1L, n_obs, by = batch_size)
    for (s in starts) {
      idx <- perm[s:min(s + batch_size - 1L, n_obs)]
      opt$zero_grad()
      preds <- model(x_tr[idx, ])
      loss  <- torch::nnf_smooth_l1_loss(preds, y_tr[idx])
      loss$backward()
      torch::nn_utils_clip_grad_norm_(model$parameters, max_norm = 2.0)
      opt$step()
    }
    sched$step()
  }
  
  model$eval()
  ev_preds <- torch::with_no_grad({
    pmax(as.numeric(model(x_ev)$to(device = "cpu")), 0)
  })
  
  list(preds = ev_preds, model = model, recipe = nn_rec)
}

#' Train 4-family ensemble (LightGBM + XGBoost + Ranger + Torch ResMLP) on Chemsys-Grouped CV
train_cryolattice_ensemble <- function(regimes, n_cores = max(1L, parallel::detectCores() - 1L),
                                       torch_epochs = 30L) {
  train_df <- regimes$train_data
  test_df  <- regimes$test_data
  folds    <- regimes$regime_b_grouped
  tree_rec <- build_tree_recipe(train_df)
  
  ctrl_stack <- stacks::control_stack_grid()
  metrics_fn <- yardstick::metric_set(yardstick::rmse, yardstick::mae, yardstick::rsq)
  
  # 1. LightGBM (bonsai)
  message("[Ensemble 1/4] Tuning LightGBM on Chemical-System-Grouped CV...")
  lgb_spec <- parsnip::boost_tree(
    trees = tune(), tree_depth = tune(), learn_rate = 0.04, min_n = 15, mtry = 0.7
  ) |>
    parsnip::set_engine("lightgbm", counts = FALSE, num_threads = n_cores, verbose = -1) |>
    parsnip::set_mode("regression")
  
  lgb_grid <- tibble(trees = c(600L, 1000L, 1400L), tree_depth = c(7L, 10L, 12L))
  lgb_res <- tune::tune_grid(
    workflows::workflow() |> workflows::add_recipe(tree_rec) |> workflows::add_model(lgb_spec),
    resamples = folds, grid = lgb_grid, metrics = metrics_fn, control = ctrl_stack
  )
  
  # 2. XGBoost
  message("[Ensemble 2/4] Tuning XGBoost on Chemical-System-Grouped CV...")
  xgb_spec <- parsnip::boost_tree(
    trees = tune(), tree_depth = tune(), learn_rate = 0.04, min_n = 15, loss_reduction = 0.01, mtry = 0.7, sample_size = 0.8
  ) |>
    parsnip::set_engine("xgboost", counts = FALSE, nthread = n_cores) |>
    parsnip::set_mode("regression")
  
  xgb_grid <- tibble(trees = c(600L, 1000L), tree_depth = c(6L, 9L))
  xgb_res <- tune::tune_grid(
    workflows::workflow() |> workflows::add_recipe(tree_rec) |> workflows::add_model(xgb_spec),
    resamples = folds, grid = xgb_grid, metrics = metrics_fn, control = ctrl_stack
  )
  
  # 3. Random Forest (Ranger)
  message("[Ensemble 3/4] Tuning Ranger Random Forest on Chemical-System-Grouped CV...")
  rf_spec <- parsnip::rand_forest(trees = 400L, min_n = tune()) |>
    parsnip::set_engine("ranger", num.threads = n_cores, importance = "impurity") |>
    parsnip::set_mode("regression")
  
  rf_grid <- tibble(min_n = c(3L, 10L))
  rf_res <- tune::tune_grid(
    workflows::workflow() |> workflows::add_recipe(tree_rec) |> workflows::add_model(rf_spec),
    resamples = folds, grid = rf_grid, metrics = metrics_fn, control = ctrl_stack
  )
  
  # 4. Native R Torch Residual MLP (strict out-of-fold predictions on identical folds)
  message("[Ensemble 4/4] Training Torch Residual MLP across 5 Grouped CV folds...")
  n_train <- nrow(train_df)
  torch_oof <- numeric(n_train)
  
  for (i in seq_along(folds$splits)) {
    sp <- folds$splits[[i]]
    val_idx <- as.integer(setdiff(seq_len(n_train), sp$in_id))
    fold_fit <- fit_predict_torch_resmlp(
      train_df = rsample::analysis(sp),
      eval_df  = rsample::assessment(sp),
      epochs   = torch_epochs,
      seed     = 2026L + i
    )
    torch_oof[val_idx] <- fold_fit$preds
  }
  torch_final <- fit_predict_torch_resmlp(train_df, test_df, epochs = torch_epochs, seed = 2026L)
  
  # Tidymodels Stacks (Tree + Forest Ensemble)
  message("[Stacking] Blending tidymodels candidates via stacks...")
  tree_stack <- stacks::stacks() |>
    stacks::add_candidates(lgb_res) |>
    stacks::add_candidates(xgb_res) |>
    stacks::add_candidates(rf_res) |>
    stacks::blend_predictions(metric = yardstick::metric_set(yardstick::rmse)) |>
    stacks::fit_members()
  
  # Extract best individual OOF & holdout test predictions for all 4 families
  best_oof <- function(tune_res) {
    best_cfg <- tune::select_best(tune_res, metric = "rmse")$.config
    tune::collect_predictions(tune_res) |>
      filter(.config == best_cfg) |>
      arrange(.row) |>
      pull(.pred) |>
      pmax(0)
  }
  
  fit_best_wf <- function(tune_res, wf) {
    best_p <- tune::select_best(tune_res, metric = "rmse")
    parsnip::fit(tune::finalize_workflow(wf, best_p), data = train_df)
  }
  
  lgb_wf_best <- fit_best_wf(lgb_res, workflows::workflow() |> workflows::add_recipe(tree_rec) |> workflows::add_model(lgb_spec))
  xgb_wf_best <- fit_best_wf(xgb_res, workflows::workflow() |> workflows::add_recipe(tree_rec) |> workflows::add_model(xgb_spec))
  rf_wf_best  <- fit_best_wf(rf_res,  workflows::workflow() |> workflows::add_recipe(tree_rec) |> workflows::add_model(rf_spec))
  
  oof_matrix <- cbind(
    lightgbm    = best_oof(lgb_res),
    xgboost     = best_oof(xgb_res),
    ranger      = best_oof(rf_res),
    torch_mlp   = torch_oof
  )
  
  # 4-Family Non-Negative Ridge Meta-Learner (fusing Trees + Forest + Deep Learning)
  set.seed(2026)
  meta_cv <- glmnet::cv.glmnet(
    x = oof_matrix,
    y = train_df$critical_temp,
    alpha = 0,
    lower.limits = 0,
    intercept = FALSE
  )
  meta_weights <- as.numeric(coef(meta_cv, s = "lambda.min"))[-1]
  names(meta_weights) <- colnames(oof_matrix)
  meta_weights <- meta_weights / sum(meta_weights)
  
  # Untouched Chemical-System Holdout Test Evaluation
  test_preds_tbl <- tibble(
    material        = test_df$material,
    material_family = test_df$material_family,
    chemsys_key     = test_df$chemsys_key,
    truth           = test_df$critical_temp,
    lightgbm        = pmax(predict(lgb_wf_best, test_df)$.pred, 0),
    xgboost         = pmax(predict(xgb_wf_best, test_df)$.pred, 0),
    ranger          = pmax(predict(rf_wf_best,  test_df)$.pred, 0),
    torch_mlp       = torch_final$preds,
    tidymodels_stack = pmax(predict(tree_stack, test_df)$.pred, 0)
  ) |>
    mutate(
      cryolattice_4family_stack = pmax(
        lightgbm * meta_weights["lightgbm"] +
          xgboost  * meta_weights["xgboost"] +
          ranger   * meta_weights["ranger"] +
          torch_mlp * meta_weights["torch_mlp"],
        0
      )
    )
  
  model_cols <- c("lightgbm", "xgboost", "ranger", "torch_mlp",
                  "tidymodels_stack", "cryolattice_4family_stack")
  
  holdout_leaderboard <- map_dfr(model_cols, function(m) {
    tibble(
      model  = m,
      rmse_K = round(yardstick::rmse_vec(test_preds_tbl$truth, test_preds_tbl[[m]]), 3),
      mae_K  = round(yardstick::mae_vec(test_preds_tbl$truth, test_preds_tbl[[m]]), 3),
      rsq    = round(yardstick::rsq_vec(test_preds_tbl$truth, test_preds_tbl[[m]]), 4)
    )
  }) |>
    arrange(rmse_K)
  
  list(
    holdout_leaderboard = holdout_leaderboard,
    meta_weights = tibble(model = names(meta_weights), weight = round(meta_weights, 4)),
    oof_predictions = as_tibble(oof_matrix) |>
      mutate(
        truth = train_df$critical_temp,
        material_family = train_df$material_family,
        cryolattice_oof = pmax(
          lightgbm * meta_weights["lightgbm"] +
            xgboost  * meta_weights["xgboost"] +
            ranger   * meta_weights["ranger"] +
            torch_mlp * meta_weights["torch_mlp"],
          0
        )
      ),
    test_predictions = test_preds_tbl,
    tree_stack = tree_stack,
    lgb_wf = lgb_wf_best,
    xgb_wf = xgb_wf_best,
    rf_wf = rf_wf_best,
    lgb_res = lgb_res,
    torch_final = torch_final
  )
}

