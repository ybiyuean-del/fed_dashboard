if (dir.exists(".r-library")) .libPaths(c(normalizePath(".r-library"), .libPaths()))
a <- source("app.R", encoding = "UTF-8")$value
stopifnot(inherits(a, "shiny.appobj"))
shiny::testServer(server, {
  session$setInputs(date_range = date_range, date_range_34 = date_range,
    date_range_34b = date_range, date_range_5b = date_range,
    macro_var = "CoreCPI_yoy", market_window = "dgs2_chg", market_regime = "All regimes")
  for (id in c("plot_timeline", "plot_signal_action", "stat_hawkish_hike",
    "stat_dovish_cut", "stat_overall_align", "table_divergence", "summary_stats",
    "plot_mkt_timeline", "table_agreement")) stopifnot(!is.null(output[[id]]))
  for (window in unname(MARKET_WINDOW_CHOICES)) {
    session$setInputs(market_window = window)
    stopifnot(!is.null(output$plot_mkt_timeline), !is.null(output$table_agreement))
  }
  for (macro in unname(MACRO_CHOICES)) {
    session$setInputs(macro_var = macro)
    stopifnot(!is.null(output$plot_timeline))
  }
})
message("Dashboard outputs rendered successfully")
