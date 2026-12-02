# =============================================================================
# Fetch daily Treasury yields from FRED and compute yield changes
# on FOMC statement dates.
#
# Columns added (only if not already present, existing columns untouched):
#
# =============================================================================

library(tidyverse)
library(lubridate)
library(fredr)

source("preprocessing/project_setup.R")
setup_final_project()
setup_fred_key()

df <- read_csv("data/merged_data.csv", show_col_types = FALSE) %>%
  mutate(date = as.Date(date))

cat("Loaded merged_data.csv:", nrow(df), "rows,", ncol(df), "columns\n")
cat("Existing columns:", paste(names(df), collapse=", "), "\n\n")

# Drop old market columns if re-running (avoids duplicate columns)
mkt_cols <- c(
  "dgs2_chg", "dgs10_chg", "term_spread_chg", "mkt_reaction",
  "dgs2_pre5_chg", "dgs2_post1_chg", "dgs2_post5_chg", "dgs2_post10_chg",
  "dgs10_pre5_chg", "dgs10_post1_chg", "dgs10_post5_chg", "dgs10_post10_chg"
)
df <- df %>% select(-any_of(mkt_cols))

fomc_dates <- df$date

fetch_yield <- function(series_id, start = "2015-01-01", end = "2025-12-31") {
  fredr(
    series_id         = series_id,
    observation_start = as.Date(start),
    observation_end   = as.Date(end)
  ) %>%
    select(date, value) %>%
    rename(!!series_id := value) %>%
    filter(!is.na(.data[[series_id]]))
}

cat("Fetching DGS2...\n")
dgs2  <- fetch_yield("DGS2")
cat("Fetching DGS10...\n")
dgs10 <- fetch_yield("DGS10")

yields <- full_join(dgs2, dgs10, by = "date") %>%
  arrange(date) %>%
  mutate(term_spread = DGS10 - DGS2)

value_at <- function(x, idx) {
  if (length(idx) == 0 || is.na(idx) || idx < 1 || idx > length(x)) return(NA_real_)
  x[[idx]]
}

market_chg <- fomc_dates %>%
  map_dfr(function(d) {
    idx <- which(yields$date >= d)[1]
    if (length(idx) == 0 || is.na(idx)) {
      return(tibble(date = d, dgs2_chg = NA_real_,
                    dgs10_chg = NA_real_, term_spread_chg = NA_real_,
                    dgs2_pre5_chg = NA_real_, dgs2_post1_chg = NA_real_,
                    dgs2_post5_chg = NA_real_, dgs2_post10_chg = NA_real_,
                    dgs10_pre5_chg = NA_real_, dgs10_post1_chg = NA_real_,
                    dgs10_post5_chg = NA_real_, dgs10_post10_chg = NA_real_))
    }
    dgs2_now <- value_at(yields$DGS2, idx)
    dgs10_now <- value_at(yields$DGS10, idx)
    spread_now <- value_at(yields$term_spread, idx)

    tibble(
      date            = d,
      dgs2_chg        = dgs2_now - value_at(yields$DGS2, idx - 1),
      dgs10_chg       = dgs10_now - value_at(yields$DGS10, idx - 1),
      term_spread_chg = spread_now - value_at(yields$term_spread, idx - 1),
      dgs2_pre5_chg   = value_at(yields$DGS2, idx - 1) - value_at(yields$DGS2, idx - 6),
      dgs2_post1_chg  = value_at(yields$DGS2, idx + 1) - dgs2_now,
      dgs2_post5_chg  = value_at(yields$DGS2, idx + 5) - dgs2_now,
      dgs2_post10_chg = value_at(yields$DGS2, idx + 10) - dgs2_now,
      dgs10_pre5_chg   = value_at(yields$DGS10, idx - 1) - value_at(yields$DGS10, idx - 6),
      dgs10_post1_chg  = value_at(yields$DGS10, idx + 1) - dgs10_now,
      dgs10_post5_chg  = value_at(yields$DGS10, idx + 5) - dgs10_now,
      dgs10_post10_chg = value_at(yields$DGS10, idx + 10) - dgs10_now
    )
  })

market_chg <- market_chg %>%
  mutate(
    mkt_reaction = case_when(
      is.na(dgs2_chg)  ~ NA_character_,
      dgs2_chg >  0.05 ~ "Hawkish",
      dgs2_chg < -0.05 ~ "Dovish",
      TRUE             ~ "Neutral"
    )
  )

# All pre-existing columns (from 06 and 07 scripts) are preserved intact.
df_out <- df %>%
  left_join(
    market_chg %>% select(any_of(c(
      "date", "dgs2_chg", "dgs10_chg", "term_spread_chg", "mkt_reaction",
      "dgs2_pre5_chg", "dgs2_post1_chg", "dgs2_post5_chg", "dgs2_post10_chg",
      "dgs10_pre5_chg", "dgs10_post1_chg", "dgs10_post5_chg", "dgs10_post10_chg"
    ))),
    by = "date"
  )

cat("Output:", nrow(df_out), "rows,", ncol(df_out), "columns\n")

write_csv(df_out, "data/merged_data.csv")

cat("\nDone. Market reaction columns added:\n")
cat("  dgs2_chg:        ", sum(!is.na(df_out$dgs2_chg)),        "non-NA\n")
cat("  dgs10_chg:       ", sum(!is.na(df_out$dgs10_chg)),       "non-NA\n")
cat("  term_spread_chg: ", sum(!is.na(df_out$term_spread_chg)), "non-NA\n")
cat("  dgs2_pre5_chg:   ", sum(!is.na(df_out$dgs2_pre5_chg)),   "non-NA\n")
cat("  dgs2_post1_chg:  ", sum(!is.na(df_out$dgs2_post1_chg)),  "non-NA\n")
cat("  dgs2_post5_chg:  ", sum(!is.na(df_out$dgs2_post5_chg)),  "non-NA\n")
cat("  dgs2_post10_chg: ", sum(!is.na(df_out$dgs2_post10_chg)), "non-NA\n")
cat("  mkt_reaction:\n")
print(table(df_out$mkt_reaction, useNA = "always"))

cat("\nAll columns in output:\n")
cat(paste(names(df_out), collapse = ", "), "\n")
