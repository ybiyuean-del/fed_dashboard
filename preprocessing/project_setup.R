# Run preprocessing from the repository root.
setup_final_project <- function() {
  if (!file.exists("app.R") || !dir.exists("preprocessing"))
    stop("Run this script from the repository root.", call. = FALSE)
  dir.create("data", showWarnings = FALSE)
  invisible(normalizePath(getwd()))
}
setup_fred_key <- function() {
  key <- Sys.getenv("FRED_API_KEY")
  if (!nzchar(key)) stop("Set FRED_API_KEY in your environment or .Renviron.", call. = FALSE)
  fredr::fredr_set_key(key)
  invisible(NULL)
}
