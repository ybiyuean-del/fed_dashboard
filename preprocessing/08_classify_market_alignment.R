library(tidyverse)

source("preprocessing/project_setup.R")
setup_final_project()

direction_from_signal <- function(x) {
  case_when(
    x == "Hawkish" ~ 1,
    x == "Dovish" ~ -1,
    x == "Neutral" ~ 0,
    TRUE ~ NA_real_
  )
}

direction_from_action <- function(x) {
  case_when(
    x == "hike" ~ 1,
    x == "cut" ~ -1,
    x == "hold" ~ 0,
    TRUE ~ NA_real_
  )
}

direction_from_yield <- function(x, threshold = 0.05) {
  case_when(
    is.na(x) ~ NA_real_,
    x > threshold ~ 1,
    x < -threshold ~ -1,
    TRUE ~ 0
  )
}

label_direction <- function(x) {
  case_when(
    x == 1 ~ "Hawkish",
    x == -1 ~ "Dovish",
    x == 0 ~ "Neutral",
    TRUE ~ NA_character_
  )
}

classify_market_role <- function(alignment, signal_dir, action_dir, market_dir) {
  case_when(
    is.na(alignment) | is.na(signal_dir) | is.na(action_dir) | is.na(market_dir) ~ NA_character_,
    alignment == "Aligned" ~ "Action aligned",
    signal_dir == 0 ~ "Neutral text signal",
    alignment == "Partial" & action_dir == 0 & market_dir == signal_dir ~ "Yield with text; next action hold",
    alignment == "Partial" & action_dir == 0 & market_dir == 0 ~ "Yield within 5 bp; next action hold",
    market_dir == -signal_dir & market_dir != 0 ~ "Yield opposite to text",
    alignment == "Diverged" & market_dir == action_dir & action_dir != 0 ~ "Yield with next action",
    market_dir == signal_dir ~ "Yield with text",
    TRUE ~ "Other direction pattern"
  )
}

df <- read_csv("data/merged_data.csv", show_col_types = FALSE) %>%
  mutate(
    alignment = case_when(
      signal_category == "Hawkish" & next_policy_action == "hike" ~ "Aligned",
      signal_category == "Dovish" & next_policy_action == "cut" ~ "Aligned",
      signal_category == "Neutral" & next_policy_action == "hold" ~ "Aligned",
      signal_category == "Hawkish" & next_policy_action == "cut" ~ "Diverged",
      signal_category == "Dovish" & next_policy_action == "hike" ~ "Diverged",
      is.na(next_policy_action) ~ NA_character_,
      TRUE ~ "Partial"
    ),
    signal_direction = direction_from_signal(signal_category),
    next_action_direction = direction_from_action(next_policy_action),
    market_direction_same_day = direction_from_yield(dgs2_chg),
    market_direction_pre5 = direction_from_yield(dgs2_pre5_chg),
    market_direction_post5 = direction_from_yield(dgs2_post5_chg),
    market_reaction_same_day = label_direction(market_direction_same_day),
    market_reaction_pre5 = label_direction(market_direction_pre5),
    market_reaction_post5 = label_direction(market_direction_post5),
    market_mediation_role = classify_market_role(
      alignment,
      signal_direction,
      next_action_direction,
      market_direction_same_day
    )
  )

write_csv(df, "data/merged_data.csv")

cat("Market mediation columns added:\n")
cols <- c(
  "signal_direction", "next_action_direction",
  "market_direction_same_day", "market_direction_pre5", "market_direction_post5",
  "market_reaction_same_day", "market_reaction_pre5", "market_reaction_post5",
  "market_mediation_role"
)
for (col in cols) {
  cat(sprintf("  %-28s %d non-NA\n", col, sum(!is.na(df[[col]]))))
}
cat("\nMarket mediation role distribution:\n")
print(table(df$market_mediation_role, useNA = "always"))
