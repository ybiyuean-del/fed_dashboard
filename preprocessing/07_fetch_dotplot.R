# =============================================================================
# 07_fetch_dotplot.R  (v2)
# Fetch Fed dot plot projections using ALFRED vintage-date queries.
#
# FRED series:
#
# Strategy: for each quarterly FOMC meeting date, query ALFRED for the
# vintage of FEDTARMD as-of that date. The observations give year-end
# projections for the current and future years. We extract:
#
# Requires: fredr >= 0.3.0
# =============================================================================

library(tidyverse)
library(lubridate)
library(fredr)

source("preprocessing/project_setup.R")
setup_final_project()
setup_fred_key()

df <- read_csv("data/merged_data.csv", show_col_types = FALSE) %>%
  mutate(date = as.Date(date))

# Quarterly meetings only (dot plot released at March, June, Sept, Dec)
quarterly_meetings <- df %>%
  filter(month(date) %in% c(3, 6, 9, 12))

cat("Quarterly meetings:", nrow(quarterly_meetings), "\n")

longerrun_raw <- fredr(
  series_id         = "FEDTARMDLR",
  observation_start = as.Date("2015-01-01"),
  observation_end   = as.Date("2025-12-31")
) %>%
  select(date, value) %>%
  rename(dot_longerrun = value)

cat("FEDTARMDLR (longer-run) observations:", nrow(longerrun_raw), "\n")

# FEDTARMD is annual: each obs = projected year-end rate for a calendar year.
# Using realtime_start = realtime_end = meeting date retrieves the vintage
# published at that meeting (ALFRED historical revisions).

get_dot_projections <- function(meeting_date) {
  yr <- year(meeting_date)
  tryCatch({
    raw <- fredr(
      series_id         = "FEDTARMD",
      realtime_start    = meeting_date,
      realtime_end      = meeting_date,
      observation_start = as.Date(paste0(yr,   "-01-01")),
      observation_end   = as.Date(paste0(yr+2, "-12-31"))
    ) %>%
      select(date, value) %>%
      mutate(proj_year = year(date))

    tibble(
      date         = meeting_date,
      dot_thisyr   = raw %>% filter(proj_year == yr)   %>% pull(value) %>% first(),
      dot_nextyear = raw %>% filter(proj_year == yr+1) %>% pull(value) %>% first()
    )
  }, error = function(e) {
    tibble(date = meeting_date, dot_thisyr = NA_real_, dot_nextyear = NA_real_)
  })
}

cat("Fetching year-end projections...\n")
dot_projections <- quarterly_meetings$date %>%
  map_dfr(function(d) {
    Sys.sleep(0.1)
    get_dot_projections(d)
  })

cat("Non-NA dot_thisyr:", sum(!is.na(dot_projections$dot_thisyr)), "\n")
cat("Non-NA dot_nextyear:", sum(!is.na(dot_projections$dot_nextyear)), "\n")

dot_all <- dot_projections %>%
  left_join(longerrun_raw, by = "date")

dot_col_names <- c("dot_thisyr","dot_nextyear","dot_longerrun","dot_implied_change")

df_out <- df %>%
  select(-any_of(dot_col_names)) %>%
  left_join(dot_all, by = "date") %>%
  mutate(
    dot_implied_change = dot_nextyear - rate_actual
  )

write_csv(df_out, "data/merged_data.csv")

cat("\nDone. Dot plot columns:\n")
for (col in dot_col_names) {
  n <- sum(!is.na(df_out[[col]]))
  cat(sprintf("  %-22s  %d non-NA\n", col, n))
}

cat("\nSample with dot data:\n")
df_out %>%
  filter(!is.na(dot_thisyr)) %>%
  select(date, signal_category, rate_actual, dot_thisyr,
         dot_nextyear, dot_longerrun, dot_implied_change) %>%
  print(n = 15)
