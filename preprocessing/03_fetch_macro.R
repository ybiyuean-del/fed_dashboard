# =============================================================================
# 03_fetch_macro.R
# =============================================================================

library(fredr)
library(tidyverse)
library(lubridate)

source("preprocessing/project_setup.R")
setup_final_project()

dir.create("data", showWarnings = FALSE)

# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
setup_fred_key()

START_DATE <- as.Date("2014-01-01")
END_DATE   <- Sys.Date()

# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
series_info <- tribble(
  ~series_id,    ~label,                      ~frequency,
  "CPIAUCSL",    "CPI (All Items)",            "monthly",
  "CPILFESL",    "Core CPI (ex food/energy)",  "monthly",
  "PCEPILFE",    "Core PCE",                   "monthly",
  "UNRATE",      "Unemployment Rate",           "monthly",
  "GDPC1",       "Real GDP (quarterly)",        "quarterly",
  "FEDFUNDS",    "Effective Fed Funds Rate",    "monthly",
  "DFF",         "Daily Fed Funds Rate",        "daily",
  "T10Y2Y",      "10Y-2Y Treasury Spread",      "daily",
  "T10YFF",      "10Y Treasury minus FF Rate",  "daily",
  "UMCSENT",     "Consumer Sentiment (UMich)",  "monthly"
)

# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
fetch_series <- function(series_id, label) {
  message(paste("Downloading:", series_id, "-", label))
  
  tryCatch({
    data <- fredr(
      series_id         = series_id,
      observation_start = START_DATE,
      observation_end   = END_DATE,
      frequency         = NULL    # \u6dc7\u6fc7\u5bd4\u9358\u71b7\ue750\u68f0\u6220\u5dfc
    ) %>%
      select(date, value) %>%
      rename(!!series_id := value)
    
    return(data)
    
  }, error = function(e) {
    stop(paste("FRED download failed:", series_id, conditionMessage(e)), call. = FALSE)
  })
}

# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
cat("=== \u6d93\u5b2d\u6d47\u7039\u5fda\ue747\u93c1\u7248\u5d41 ===\n")

monthly_series <- c("CPIAUCSL", "CPILFESL", "PCEPILFE", "UNRATE", "FEDFUNDS", "UMCSENT")

monthly_list <- map2(
  monthly_series,
  series_info$label[series_info$series_id %in% monthly_series],
  fetch_series
)

macro_monthly <- monthly_list %>%
  compact() %>%
  reduce(full_join, by = "date") %>%
  arrange(date)

macro_monthly <- macro_monthly %>%
  arrange(date) %>%
  mutate(
    CPI_yoy     = (CPIAUCSL / lag(CPIAUCSL, 12) - 1) * 100,
    CoreCPI_yoy = (CPILFESL / lag(CPILFESL, 12) - 1) * 100,
    CorePCE_yoy = (PCEPILFE / lag(PCEPILFE, 12) - 1) * 100
  )

write_csv(macro_monthly, "data/macro_monthly.csv")
cat("\u6dc7\u6fc6\u74e8: data/macro_monthly.csv\n")

# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
cat("\n=== \u6d93\u5b2d\u6d47\u93c3\u30e5\u5bb3\u93c1\u7248\u5d41 ===\n")

daily_series <- c("DFF", "T10Y2Y", "T10YFF")

daily_list <- map2(
  daily_series,
  series_info$label[series_info$series_id %in% daily_series],
  fetch_series
)

macro_daily <- daily_list %>%
  compact() %>%
  reduce(full_join, by = "date") %>%
  arrange(date)

write_csv(macro_daily, "data/macro_daily.csv")
cat("\u6dc7\u6fc6\u74e8: data/macro_daily.csv\n")

# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
cat("\n=== \u6d93\u5b2d\u6d47GDP (\u701b\uff45\u5bb3) ===\n")

gdp <- fetch_series("GDPC1", "Real GDP")
if (!is.null(gdp)) {
  gdp <- gdp %>%
    mutate(GDPC1_growth = (GDPC1 / lag(GDPC1, 4) - 1) * 100)   # YoY
  write_csv(gdp, "data/gdp_quarterly.csv")
  cat("\u6dc7\u6fc6\u74e8: data/gdp_quarterly.csv\n")
}

# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
cat("\n=== \u93cb\u52eb\u7f13FOMC\u93c3\u30e6\u6e61\u7035\u7470\u7c32\u9352\u2543\u5dfc\u741b?===\n")

if (file.exists("data/fomc_statements.csv")) {
  fomc_dates_df <- read_csv("data/fomc_statements.csv", show_col_types = FALSE) %>%
    select(date) %>%
    distinct() %>%
    arrange(date)
  
  fomc_rates <- fomc_dates_df %>%
    mutate(
      year_month = floor_date(date, "month")
    ) %>%
    left_join(
      macro_monthly %>% select(date, FEDFUNDS) %>% rename(year_month = date),
      by = "year_month"
    ) %>%
    arrange(date) %>%
    mutate(
      rate_change_bp = (FEDFUNDS - lag(FEDFUNDS)) * 100,   # basis points
      policy_action  = case_when(
        rate_change_bp > 10  ~ "hike",
        rate_change_bp < -10 ~ "cut",
        is.na(rate_change_bp) ~ NA_character_,
        TRUE                 ~ "hold"
      )
    )
  
  write_csv(fomc_rates, "data/fomc_rates.csv")
  cat("\u6dc7\u6fc6\u74e8: data/fomc_rates.csv\n")
  cat(paste("\n\u9352\u2543\u5dfc\u9359\u6a3a\u5bf2\u9352\u55d7\u7af7:\n"))
  print(table(fomc_rates$policy_action))
}

cat("\n=== \u7039\u5fda\ue747\u93c1\u7248\u5d41\u6d93\u5b2d\u6d47\u7039\u5c7e\u579a ===\n")
