# Daily yield windows are descriptive, not intraday announcement surprises.
library(tidyverse)
library(lubridate)
library(fredr)
source("preprocessing/project_setup.R")
source("preprocessing/time_alignment.R")
setup_final_project()
setup_fred_key()
df <- read_csv("data/merged_data.csv", show_col_types = FALSE)
fetch_yield <- function(id) {
  fredr(series_id = id, observation_start = min(df$date) - 25,
    observation_end = min(Sys.Date(), max(df$date) + 30)) %>% select(date, value)
}
dgs2 <- market_windows(fetch_yield("DGS2"), df$date, "dgs2")
dgs10 <- market_windows(fetch_yield("DGS10"), df$date, "dgs10")
# Each maturity uses its own non-missing trading observations.
df <- df %>% select(-matches("^dgs(2|10)_"), -any_of(c("term_spread_chg", "mkt_reaction"))) %>%
  left_join(dgs2, by = "date") %>% left_join(dgs10, by = "date") %>%
  mutate(term_spread_chg = if_else(dgs2_measurement_date == dgs10_measurement_date &
    dgs2_previous_date == dgs10_previous_date, dgs10_chg - dgs2_chg, NA_real_),
    mkt_reaction = case_when(is.na(dgs2_chg) ~ NA_character_,
      dgs2_chg > 0.05 ~ "Hawkish", dgs2_chg < -0.05 ~ "Dovish", TRUE ~ "Neutral"))
write_csv(df, "data/merged_data.csv")
