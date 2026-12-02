if (dir.exists(".r-library")) .libPaths(c(normalizePath(".r-library"), .libPaths()))
shiny::runApp(".", launch.browser = interactive())
