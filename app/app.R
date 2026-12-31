# app/app.R
# CryoLattice-R Interactive Superconductor Screening & Diagnostics Workbench (bslib)

suppressPackageStartupMessages({
  library(shiny)
  library(bslib)
  library(dplyr)
  library(tidyr)
  library(ggplot2)
  library(scales)
})

resolve_root <- function() {
  if (file.exists("models/pins_local/cryolattice_serving_bundle.rds")) return(".")
  if (file.exists("../models/pins_local/cryolattice_serving_bundle.rds")) return("..")
  stop("Serving bundle missing. Run export_cryolattice_artifacts() or targets::tar_make() first.")
}

BUNDLE <- readRDS(file.path(resolve_root(), "models/pins_local/cryolattice_serving_bundle.rds"))

# Enterprise dark-emerald, silver, and gold visual palette
PAL_BG     <- "#0C1411"
PAL_CARD   <- "#121E1A"
PAL_BORDER <- "#243830"
PAL_TEXT   <- "#E5ECE9"
PAL_SILVER <- "#9BA8A3"
PAL_GREEN  <- "#1F8A65"
PAL_TEAL   <- "#38B28B"
PAL_GOLD   <- "#D4AF37"

cryo_gg_theme <- function() {
  theme_minimal(base_size = 12) +
    theme(
      plot.background   = element_rect(fill = PAL_CARD, color = NA),
      panel.background  = element_rect(fill = PAL_CARD, color = NA),
      panel.grid.major  = element_line(color = "#1F302A", linewidth = 0.35),
      panel.grid.minor  = element_blank(),
      text              = element_text(color = PAL_TEXT),
      axis.text         = element_text(color = PAL_SILVER),
      axis.title        = element_text(color = PAL_TEXT, face = "bold"),
      plot.title        = element_text(color = PAL_TEXT, face = "bold", size = 13),
      plot.subtitle     = element_text(color = PAL_SILVER, size = 10),
      legend.background = element_rect(fill = PAL_CARD, color = NA),
      legend.key        = element_rect(fill = PAL_CARD, color = NA),
      strip.background  = element_rect(fill = "#182822", color = NA),
      strip.text        = element_text(color = PAL_TEXT, face = "bold")
    )
}

ui <- page_navbar(
  title = tags$span(
    style = "font-weight:700; letter-spacing:0.6px; color:#E5ECE9;",
    "CryoLattice-R",
    tags$span(style = "color:#D4AF37; font-weight:400; font-size:0.85em; margin-left:8px;",
              "Materials Informatics Workbench")
  ),
  theme = bs_theme(
    version   = 5,
    bg        = PAL_BG,
    fg        = PAL_TEXT,
    primary   = PAL_GREEN,
    secondary = "#6E7F78",
    warning   = PAL_GOLD,
    base_font = font_google("Inter"),
    code_font = font_google("JetBrains Mono")
  ),
  fillable = FALSE,
  
  # Tab 1: Candidate Screener
  nav_panel(
    "Candidate Screener",
    layout_sidebar(
      sidebar = sidebar(
        title = "Screening Filters",
        bg = PAL_CARD,
        selectInput(
          "fam_filter", "Superconductor Family",
          choices  = c("All Families", levels(BUNDLE$holdout_screen$material_family)),
          selected = "All Families"
        ),
        sliderInput("min_lower_pi", "Min Mondrian 90% Lower Bound (K)", min = 0, max = 110, value = 60, step = 1),
        sliderInput("max_ad_pctl",  "Max Applicability Domain Percentile", min = 10, max = 100, value = 90, step = 5),
        checkboxInput("ln2_only", "LN2-Confident Only (Lower PI >= 77 K)", value = FALSE),
        hr(),
        tags$small(
          style = paste0("color:", PAL_SILVER, ";"),
          paste0("Model: ", BUNDLE$model_name, " | Holdout n = ", nrow(BUNDLE$holdout_screen))
        )
      ),
      layout_column_wrap(
        width = "210px",
        fill = FALSE,
        value_box(
          title = "Filtered Candidates",
          value = textOutput("kpi_n"),
          theme = value_box_theme(bg = "#132921", fg = PAL_TEXT)
        ),
        value_box(
          title = "Median Pred Tc (K)",
          value = textOutput("kpi_med_tc"),
          theme = value_box_theme(bg = "#132921", fg = PAL_TEXT)
        ),
        value_box(
          title = "Empirical 90% Coverage",
          value = textOutput("kpi_cov"),
          theme = value_box_theme(bg = "#192622", fg = PAL_TEXT)
        ),
        value_box(
          title = "Mean AD Percentile",
          value = textOutput("kpi_ad"),
          theme = value_box_theme(bg = "#21261E", fg = PAL_GOLD)
        )
      ),
      card(
        card_header("Top Screened Candidates — Point Tc with 90% Mondrian Conformal Intervals"),
        plotOutput("plot_candidates", height = "380px")
      ),
      card(
        card_header("Untouched Chemical-System Holdout Candidate Table (Top 25)"),
        tableOutput("tbl_candidates")
      )
    )
  ),
  
  # Tab 2: Leakage & Optimism Gap
  nav_panel(
    "Leakage & Benchmarks",
    layout_columns(
      col_widths = breakpoints(sm = c(12, 12), lg = c(6, 6)),
      card(
        card_header("Three-Tier Validation Optimism Gap (RMSE in Kelvin)"),
        plotOutput("plot_opt_gap", height = "340px")
      ),
      card(
        card_header("Leave-One-Family-Out (LOFO) Zero-Shot Extrapolation"),
        plotOutput("plot_lofo", height = "340px")
      )
    ),
    layout_columns(
      col_widths = breakpoints(sm = c(12, 12), lg = c(6, 6)),
      card(
        card_header("Leakage & Aleatoric Experimental Noise Audit"),
        tableOutput("tbl_audit")
      ),
      card(
        card_header("Untouched Chemical-System Holdout Leaderboard (4 Model Families)"),
        tableOutput("tbl_leaderboard")
      )
    )
  ),
  
  # Tab 3: Conformal UQ & Applicability Domain
  nav_panel(
    "Conformal UQ & OOD",
    layout_columns(
      col_widths = breakpoints(sm = c(12, 12), lg = c(6, 6)),
      card(
        card_header("Global CV+ vs. Mondrian Family-Conditional Coverage (Nominal 90%)"),
        plotOutput("plot_conformal_cov", height = "340px")
      ),
      card(
        card_header("Interval Sharpness (Mean Width in Kelvin) by Family"),
        plotOutput("plot_conformal_width", height = "340px")
      )
    ),
    layout_columns(
      col_widths = breakpoints(sm = c(12, 12), lg = c(7, 5)),
      card(
        card_header("Conformal Calibration Breakdown by Superconductor Family"),
        tableOutput("tbl_conformal_fam")
      ),
      card(
        card_header("PCA Applicability Domain (OOD) Error Audit"),
        tableOutput("tbl_ad_audit")
      )
    )
  ),
  
  # Tab 4: Physics Explainability
  nav_panel(
    "Physics XAI (SHAP & ALE)",
    layout_columns(
      col_widths = breakpoints(sm = c(12, 12), lg = c(6, 6)),
      card(
        card_header("Global Exact TreeSHAP Feature Attribution (Top 12, Kelvin)"),
        plotOutput("plot_global_shap", height = "380px")
      ),
      card(
        card_header("Multicollinearity-Aware DALEX Accumulated Local Effects (ALE)"),
        plotOutput("plot_ale", height = "380px")
      )
    ),
    card(
      card_header("Flagship Holdout Material Local TreeSHAP Breakdowns (Top 5 Drivers per Family)"),
      tableOutput("tbl_flagship_shap")
    )
  )
)

server <- function(input, output, session) {
  filtered_screen <- reactive({
    df <- BUNDLE$holdout_screen |>
      filter(
        mondrian_lower >= input$min_lower_pi,
        ad_pctl <= input$max_ad_pctl
      )
    if (input$fam_filter != "All Families") {
      df <- df |> filter(as.character(material_family) == input$fam_filter)
    }
    if (isTRUE(input$ln2_only)) {
      df <- df |> filter(mondrian_lower >= 77, ad_pctl < 90)
    }
    df |> arrange(desc(mondrian_lower))
  })
  
  output$kpi_n <- renderText(scales::comma(nrow(filtered_screen())))
  output$kpi_med_tc <- renderText({
    df <- filtered_screen()
    if (nrow(df) == 0) "—" else paste0(round(median(df$lgb_pred), 1), " K")
  })
  output$kpi_cov <- renderText({
    df <- filtered_screen()
    if (nrow(df) == 0) "—" else paste0(round(100 * mean(df$mondrian_covered), 1), "%")
  })
  output$kpi_ad <- renderText({
    df <- filtered_screen()
    if (nrow(df) == 0) "—" else paste0(round(mean(df$ad_pctl), 1), "%")
  })
  
  output$plot_candidates <- renderPlot({
    df <- filtered_screen() |> slice_head(n = 15)
    validate(need(nrow(df) > 0, "No holdout materials match the current filters. Lower the minimum PI bound."))
    
    ggplot(df, aes(x = reorder(material, lgb_pred), y = lgb_pred)) +
      geom_hline(yintercept = 77, linetype = "dashed", color = PAL_GOLD, linewidth = 0.7) +
      geom_errorbar(aes(ymin = mondrian_lower, ymax = mondrian_upper),
                    width = 0.25, color = PAL_SILVER, linewidth = 0.75) +
      geom_point(aes(color = ad_tier), size = 3.2) +
      geom_point(aes(y = truth), shape = 4, size = 2.6, color = PAL_TEXT, stroke = 1.1) +
      scale_color_manual(values = c(
        "In_Domain (<75%)"    = PAL_TEAL,
        "Borderline (75-90%)" = PAL_GOLD,
        "OOD_Alert (>=90%)"   = "#D96B52"
      )) +
      coord_flip() +
      labs(
        x = NULL, y = "Critical Temperature Tc (K)", color = "AD Tier",
        subtitle = "Circles = Predicted Tc | Bars = 90% Mondrian PI | Crosses (x) = True Tc | Dashed Gold = 77 K LN2"
      ) +
      cryo_gg_theme()
  })
  
  output$tbl_candidates <- renderTable({
    filtered_screen() |>
      slice_head(n = 25) |>
      transmute(
        Material         = material,
        Family           = as.character(material_family),
        `True Tc (K)`    = round(truth, 2),
        `Pred Tc (K)`    = round(lgb_pred, 2),
        `90% PI Low (K)` = round(mondrian_lower, 2),
        `90% PI High (K)` = round(mondrian_upper, 2),
        `AD Pctl`        = round(ad_pctl, 1),
        `AD Tier`        = as.character(ad_tier)
      )
  }, striped = TRUE, hover = TRUE, spacing = "xs")
  
  output$plot_opt_gap <- renderPlot({
    df <- BUNDLE$optimism_gap_table |>
      mutate(regime_clean = factor(
        regime,
        levels = c("A_Naive_Random_CV_Raw", "B_Chemsys_Grouped_CV_Clean", "C_Leave_One_Family_Out_ZeroShot"),
        labels = c("Regime A:\nNaive Random CV", "Regime B:\nChemsys-Grouped CV", "Regime C:\nLeave-One-Family-Out")
      ))
    
    ggplot(df, aes(x = regime_clean, y = rmse, fill = regime_clean)) +
      geom_col(width = 0.55, show.legend = FALSE) +
      geom_text(aes(label = paste0(rmse, " K\n(R2=", rsq, ")")),
                vjust = -0.35, color = PAL_TEXT, size = 3.7, fontface = "bold") +
      scale_fill_manual(values = c(PAL_SILVER, PAL_GREEN, PAL_GOLD)) +
      ylim(0, max(df$rmse) * 1.22) +
      labs(x = NULL, y = "Cross-Validated RMSE (K)") +
      cryo_gg_theme()
  })
  
  output$plot_lofo <- renderPlot({
    df <- BUNDLE$lofo_by_family
    ggplot(df, aes(x = reorder(material_family, rmse_K), y = rmse_K)) +
      geom_col(fill = PAL_GREEN, width = 0.58) +
      geom_text(aes(label = paste0(rmse_K, " K (R2=", rsq, ")")),
                hjust = -0.1, color = PAL_TEXT, size = 3.4) +
      coord_flip() +
      ylim(0, max(df$rmse_K) * 1.32) +
      labs(x = NULL, y = "Zero-Shot Holdout Family RMSE (K)") +
      cryo_gg_theme()
  })
  
  output$tbl_audit       <- renderTable(BUNDLE$audit_report, striped = TRUE, spacing = "xs")
  output$tbl_leaderboard <- renderTable(BUNDLE$holdout_leaderboard, striped = TRUE, spacing = "xs")
  
  output$plot_conformal_cov <- renderPlot({
    df <- BUNDLE$conformal_by_family |>
      select(material_family, `Global CV+` = cv_cov_pct, `Mondrian Family` = mondrian_cov_pct) |>
      pivot_longer(-material_family, names_to = "method", values_to = "coverage")
    
    ggplot(df, aes(x = material_family, y = coverage, fill = method)) +
      geom_hline(yintercept = 90, linetype = "dashed", color = PAL_GOLD, linewidth = 0.7) +
      geom_col(position = position_dodge(width = 0.72), width = 0.65) +
      scale_fill_manual(values = c("Global CV+" = PAL_SILVER, "Mondrian Family" = PAL_GREEN)) +
      coord_flip() +
      ylim(0, 105) +
      labs(x = NULL, y = "Empirical Holdout Coverage (%)", fill = NULL,
           subtitle = "Dashed gold line = 90% nominal target") +
      cryo_gg_theme()
  })
  
  output$plot_conformal_width <- renderPlot({
    df <- BUNDLE$conformal_by_family |>
      select(material_family, `Global CV+` = cv_width_K, `Mondrian Family` = mondrian_width_K) |>
      pivot_longer(-material_family, names_to = "method", values_to = "width_K")
    
    ggplot(df, aes(x = material_family, y = width_K, fill = method)) +
      geom_col(position = position_dodge(width = 0.72), width = 0.65) +
      scale_fill_manual(values = c("Global CV+" = PAL_SILVER, "Mondrian Family" = PAL_TEAL)) +
      coord_flip() +
      labs(x = NULL, y = "Mean 90% Prediction Interval Width (K)", fill = NULL) +
      cryo_gg_theme()
  })
  
  output$tbl_conformal_fam <- renderTable(BUNDLE$conformal_by_family, striped = TRUE, spacing = "xs")
  output$tbl_ad_audit      <- renderTable(BUNDLE$ad_error_audit, striped = TRUE, spacing = "xs")
  
  output$plot_global_shap <- renderPlot({
    df <- BUNDLE$global_shap_importance |> slice_head(n = 12)
    ggplot(df, aes(x = reorder(feature, mean_abs_shap_K), y = mean_abs_shap_K,
                   fill = grepl("^phys_", feature))) +
      geom_col(width = 0.68) +
      scale_fill_manual(
        values = c("FALSE" = PAL_GREEN, "TRUE" = PAL_GOLD),
        labels = c("FALSE" = "UCI / Elemental", "TRUE" = "Engineered Orbital Physics")
      ) +
      coord_flip() +
      labs(x = NULL, y = "Mean |TreeSHAP| Attribution (K)", fill = "Feature Origin") +
      cryo_gg_theme()
  })
  
  output$plot_ale <- renderPlot({
    df <- BUNDLE$ale_table
    grp_col <- if ("_groups_" %in% names(df)) "_groups_" else "_label_"
    
    ggplot(df, aes(x = `_x_`, y = `_yhat_`, color = .data[[grp_col]])) +
      geom_line(linewidth = 0.95) +
      facet_wrap(~ `_vname_`, scales = "free_x", ncol = 2) +
      scale_color_manual(values = c(PAL_GOLD, PAL_TEAL, "#7FA6C9", PAL_SILVER, "#C98A6B")) +
      labs(x = "Feature Value", y = "Accumulated Local Effect on Tc (K)", color = "Family") +
      cryo_gg_theme() +
      theme(legend.position = "bottom")
  })
  
  output$tbl_flagship_shap <- renderTable(BUNDLE$flagship_local_shap, striped = TRUE, spacing = "xs")
}

shinyApp(ui, server)
