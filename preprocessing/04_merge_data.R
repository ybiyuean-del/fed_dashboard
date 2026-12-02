# =============================================================================
# 04_merge_data.R
# =============================================================================

library(tidyverse)
library(lubridate)

source("preprocessing/project_setup.R")
setup_final_project()

# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
cat("=== \u8bfb\u53d6\u6570\u636e ===\n")

scores <- read_csv("data/fomc_scores.csv", show_col_types = FALSE) %>%
  mutate(date = as.Date(date))

macro <- read_csv("data/macro_monthly.csv", show_col_types = FALSE) %>%
  mutate(date = as.Date(date))

fomc_rates <- read_csv("data/fomc_rates.csv", show_col_types = FALSE) %>%
  mutate(date = as.Date(date))

cat(paste("FOMC\u5206\u6570\u8bb0\u5f55:", nrow(scores), "\n"))
cat(paste("\u5b8f\u89c2\u6708\u5ea6\u8bb0\u5f55:", nrow(macro), "\n"))
cat(paste("\u5229\u7387\u8bb0\u5f55:", nrow(fomc_rates), "\n\n"))

# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
find_nearest_macro <- function(event_date, macro_df) {
  macro_df %>%
    filter(date <= event_date) %>%   # \u53ea\u7528event\u4e4b\u524d\u7684\u6570\u636e (\u4e0d\u7528\u672a\u6765\u4fe1\u606f)
    arrange(desc(date)) %>%
    slice(1)
}

# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
cat("=== \u5bf9\u9f50\u5b8f\u89c2\u6570\u636e ===\n")

macro_cols <- c("CPIAUCSL", "CPILFESL", "PCEPILFE", "UNRATE", 
                "FEDFUNDS", "CPI_yoy", "CoreCPI_yoy", "CorePCE_yoy")

macro_for_join <- macro %>%
  select(date, any_of(macro_cols))

scores_with_macro <- scores %>%
  mutate(
    macro_date = map(date, function(d) {
      macro_for_join %>%
        filter(date <= d) %>%
        arrange(desc(date)) %>%
        slice(1) %>%
        select(-date)    # \u4e0d\u8981macro\u7684\u65e5\u671f\u5217, \u907f\u514d\u91cd\u540d
    })
  ) %>%
  unnest_wider(macro_date)

# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
cat("=== \u5bf9\u9f50\u5229\u7387\u51b3\u5b9a ===\n")

rate_cols <- c("date", "FEDFUNDS", "rate_change_bp", "policy_action")

scores_final <- scores_with_macro %>%
  left_join(
    fomc_rates %>% select(any_of(rate_cols)) %>%
      rename(
        rate_actual    = FEDFUNDS,
        rate_change    = rate_change_bp,
        policy_action  = policy_action
      ),
    by = "date"
  )

if ("rate_actual" %in% colnames(scores_final) && "FEDFUNDS" %in% colnames(scores_final)) {
  scores_final <- scores_final %>%
    mutate(rate_actual = coalesce(rate_actual, FEDFUNDS))
}

# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
cat("=== \u6784\u9020\u5206\u6790\u53d8\u91cf ===\n")

scores_final <- scores_final %>%
  arrange(date) %>%
  mutate(
    signal_category = case_when(
      hawk_dove_score >  0.10 ~ "Hawkish",
      hawk_dove_score < -0.10 ~ "Dovish",
      TRUE                    ~ "Neutral"
    ),
    
    inflation_regime = case_when(
      CoreCPI_yoy >= 4         ~ "High Inflation (>4%)",
      CoreCPI_yoy >= 2         ~ "Moderate Inflation (2-4%)",
      !is.na(CoreCPI_yoy)      ~ "Low Inflation (<2%)",
      TRUE                     ~ NA_character_
    ),
    
    next_policy_action = lead(policy_action),
    next_rate_change   = lead(rate_change),
    
    signal_action_align = case_when(
      signal_category == "Hawkish" & next_policy_action == "hike" ~ "Aligned (Hawkish\u2192Hike)",
      signal_category == "Dovish"  & next_policy_action == "cut"  ~ "Aligned (Dovish\u2192Cut)",
      signal_category == "Neutral" & next_policy_action == "hold" ~ "Aligned (Neutral\u2192Hold)",
      !is.na(signal_category) & !is.na(next_policy_action)        ~ "Diverged",
      TRUE                                                         ~ NA_character_
    ),
    
    signal_action_gap = hawk_dove_score - (next_rate_change / 100)
  )

# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
event_labels <- tribble(
  ~date,            ~event_note,
  "2021-11-03",     "Fed says inflation 'transitory'; markets expect hold",
  "2021-12-15",     "Fed pivots: announces faster taper; inflation at 7%",
  "2022-03-16",     "First hike (+25bp) after 2yr at zero",
  "2022-06-15",     "Surprise +75bp hike (largest since 1994)",
  "2023-03-22",     "SVB collapse mid-hiking cycle",
  "2024-09-18",     "First cut since 2020 (-50bp)",
  "2020-03-15",     "Emergency cut to zero (COVID)",
  "2019-07-31",     "Mid-cycle 'insurance' cut"
) %>%
  mutate(date = as.Date(date))

scores_final <- scores_final %>%
  left_join(event_labels, by = "date")

# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
write_csv(scores_final, "data/merged_data.csv")
cat(paste("\n\u4fdd\u5b58\u81f3: data/merged_data.csv\n"))
cat(paste("\u6700\u7ec8\u8bb0\u5f55\u6570:", nrow(scores_final), "\n"))
cat(paste("\u65f6\u95f4\u8303\u56f4:", min(scores_final$date, na.rm=TRUE), "\u81f3", 
          max(scores_final$date, na.rm=TRUE), "\n"))

cat("\n--- \u4fe1\u53f7\u5206\u5e03 ---\n")
print(table(scores_final$signal_category, useNA = "ifany"))

cat("\n--- \u4fe1\u53f7vs\u884c\u52a8\u4e00\u81f4\u6027 ---\n")
print(table(scores_final$signal_action_align, useNA = "ifany"))

cat("\n--- \u5229\u7387\u53d8\u5316\u5206\u5e03 (bp) ---\n")
print(summary(scores_final$rate_change, na.rm = TRUE))
