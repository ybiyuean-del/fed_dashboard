# Install into a local library so setup needs no administrator privileges.
dir.create(".r-library", showWarnings = FALSE)
.libPaths(c(normalizePath(".r-library"), .libPaths()))
packages <- c("shiny", "bslib", "plotly", "tidyverse", "lubridate", "DT", "httr", "rvest", "fredr")
missing <- packages[!vapply(packages, requireNamespace, logical(1), quietly = TRUE)]
# GitHub's setup-r supplies a platform-specific binary repository in RSPM.
repository <- Sys.getenv("RSPM", unset = "https://cloud.r-project.org")
if (!nzchar(repository)) repository <- "https://cloud.r-project.org"
if (length(missing)) install.packages(missing, repos = repository)
still_missing <- packages[!vapply(packages, requireNamespace, logical(1), quietly = TRUE)]
if (length(still_missing)) {
  stop("Dependency installation failed: ", paste(still_missing, collapse = ", "),
       ". Review the installation errors above.", call. = FALSE)
}
message("All required R packages load successfully.")
