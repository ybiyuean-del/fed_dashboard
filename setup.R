# Install into a local library so setup needs no administrator privileges.
dir.create(".r-library", showWarnings = FALSE)
.libPaths(c(normalizePath(".r-library"), .libPaths()))
packages <- c("shiny", "bslib", "plotly", "tidyverse", "lubridate", "DT", "httr", "rvest", "fredr")
missing <- packages[!vapply(packages, requireNamespace, logical(1), quietly = TRUE)]
if (length(missing)) install.packages(missing, repos = "https://cloud.r-project.org")
