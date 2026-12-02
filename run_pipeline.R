if (.Platform$OS.type == "windows") invisible(Sys.setlocale("LC_CTYPE", "English_United States.utf8"))
# Rscript run_pipeline.R [--refresh | --from-scores]
# Default: validate the committed deployment snapshot. --refresh rebuilds online.
if (dir.exists(".r-library")) .libPaths(c(normalizePath(".r-library"), .libPaths()))
args <- commandArgs(TRUE)
if (all(c("--refresh", "--from-scores") %in% args)) stop("Choose one rebuild mode.")
if (any(c("--refresh", "--from-scores") %in% args)) {
  source("preprocessing/project_setup.R")
  setup_final_project()
  setup_fred_key()
  python <- Sys.getenv("PYTHON", unset = "python")
  steps <- c("01_fetch_fomc.R", "02_classify_statements.py", "03_fetch_macro.R",
             "04_merge_data.R", "05_fetch_market.R", "06_compute_forward_macro.R",
             "07_fetch_dotplot.R", "08_classify_market_alignment.R")
  if ("--from-scores" %in% args) {
    if (!file.exists("data/fomc_scores.csv")) stop("Saved classification data not found.")
    steps <- steps[-c(1, 2)]
  }
  for (step in steps) {
    message("Running ", step)
    file <- file.path("preprocessing", step)
    if (grepl("[.]py$", step)) {
      status <- system2(python, shQuote(file))
      if (status != 0) stop("Python classification failed.")
    } else source(file, local = new.env(parent = globalenv()), encoding = "UTF-8")
  }
}
source("tests/validate_data.R")
