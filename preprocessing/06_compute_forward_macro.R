# =============================================================================
# 06_compute_forward_macro.R
# Compute forward macro changes at user-selectable horizons (3, 6, 12 months)
# for use in Page 6 (Lag Correlation).
#
# Logic: for each FOMC date t, compute how much each macro variable changed
# over the next h months: macro(t + h) - macro(t)
# This tests whether hawk/dove scores predict future macro developments.
#
# New columns added to merged_data.csv (for h = 3, 6, 12):
#   CoreCPI_fwd3, CoreCPI_fwd6, CoreCPI_fwd12
#   CorePCE_fwd3, CorePCE_fwd6, CorePCE_fwd12
#   UNRATE_fwd3,  UNRATE_fwd6,  UNRATE_fwd12
# =============================================================================

library(tidyverse)
library(lubridate)
library(fredr)

source("preprocessing/project_setup.R")
setup_final_project()
setup_fred_key()

df <- read_csv("data/merged_data.csv", show_col_types = FALSE) %>%
  mutate(date = as.Date(date))

# We need monthly data to look up values at t+3, t+6, t+12 months
fetch_monthly <- function(series_id, start = "2014-01-01", end = "2026-12-31") {
  fredr(
    series_id         = series_id,
    observation_start = as.Date(start),
    observation_end   = as.Date(end),
    frequency         = "m"       # monthly
  ) %>%
    select(date, value) %>%
    rename(!!series_id := value)
}

cpi_m   <- fetch_monthly("CPILFESL")   # Core CPI level (index)
pce_m   <- fetch_monthly("PCEPILFE")   # Core PCE level (index)
unrate_m <- fetch_monthly("UNRATE")    # Unemployment rate

macro_monthly <- cpi_m %>%
  full_join(pce_m,    by = "date") %>%
  full_join(unrate_m, by = "date") %>%
  arrange(date)

get_macro_at <- function(target_date, macro_df, col) {
  # Find the most recent available monthly observation on or before target_date
  row <- macro_df %>%
    filter(date == floor_date(target_date, "month"), !is.na(.data[[col]])) %>%
    slice_tail(n = 1)
  if (nrow(row) == 0) return(NA_real_)
  row[[col]][1]
}

horizons <- c(3, 6, 12)   # months ahead

fwd_cols <- df$date %>%
  map_dfr(function(d) {
    result <- tibble(date = d)

    # Base values at time t
    cpi_t    <- get_macro_at(d, macro_monthly, "CPILFESL")
    pce_t    <- get_macro_at(d, macro_monthly, "PCEPILFE")
    unrate_t <- get_macro_at(d, macro_monthly, "UNRATE")

    for (h in horizons) {
      future_date <- d %m+% months(h)

      cpi_f    <- get_macro_at(future_date, macro_monthly, "CPILFESL")
      pce_f    <- get_macro_at(future_date, macro_monthly, "PCEPILFE")
      unrate_f <- get_macro_at(future_date, macro_monthly, "UNRATE")

      # Change = future - current (in index points for CPI/PCE, pp for UNRATE)
      result[[paste0("CoreCPI_fwd", h)]]  <- cpi_f    - cpi_t
      result[[paste0("CorePCE_fwd", h)]]  <- pce_f    - pce_t
      result[[paste0("UNRATE_fwd", h)]]   <- unrate_f - unrate_t
    }
    result
  })

# Drop old fwd columns if re-running
fwd_col_names <- c(
  paste0("CoreCPI_fwd", horizons),
  paste0("CorePCE_fwd", horizons),
  paste0("UNRATE_fwd",  horizons)
)

df_out <- df %>%
  select(-any_of(fwd_col_names)) %>%
  left_join(fwd_cols, by = "date")

write_csv(df_out, "data/merged_data.csv")

cat("Done. Forward macro columns added:\n")
for (col in fwd_col_names) {
  n <- sum(!is.na(df_out[[col]]))
  cat(sprintf("  %-20s  %d non-NA\n", col, n))
}
