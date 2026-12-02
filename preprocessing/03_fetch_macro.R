# Fetch economic data only. Saved text classifications are not changed.
library(tidyverse)
library(lubridate)
library(fredr)
source("preprocessing/project_setup.R")
source("preprocessing/time_alignment.R")
setup_final_project()
setup_fred_key()
meetings <- read_csv("data/fomc_scores.csv", show_col_types = FALSE)$date
stopifnot(!anyDuplicated(meetings), !is.unsorted(meetings))
series_ids <- c("CPIAUCSL", "CPILFESL", "PCEPILFE", "UNRATE")
start <- floor_date(min(meetings), "year") - years(2)
end <- Sys.Date()

# Latest revised monthly observations are used only for ex-post forward outcomes.
monthly <- map(series_ids, function(id) {
  message("Fetching latest monthly outcomes: ", id)
  fredr(series_id = id, observation_start = start, observation_end = end) %>%
    select(date, value) %>% rename(!!id := value)
}) %>% reduce(full_join, by = "date") %>% arrange(date)
write_csv(monthly, "data/macro_monthly.csv")

# Fetch the complete real-time intervals once per series, not one query per meeting.
vintages <- map_dfr(series_ids, function(id) {
  message("Fetching ALFRED historical values: ", id)
  x <- fredr(series_id = id, observation_start = start,
    observation_end = max(meetings), realtime_start = min(meetings) - 1,
    realtime_end = max(meetings) - 1, output_type = 1, limit = 100000L)
  if (nrow(x) >= 100000L) stop("Vintage response requires pagination: ", id)
  x
})
write_csv(vintages, "data/macro_vintages.csv")
events <- map_dfr(seq_along(meetings), function(i) {
  d <- meetings[i]
  row <- tibble(date = d, macro_information_cutoff = d - 1)
  for (id in series_ids) {
    x <- macro_as_of(vintages, d, id)
    row[[id]] <- x$value
    row[[paste0(id, "_observation_date")]] <- x$observation_date
    row[[paste0(id, "_known_from")]] <- x$known_from
    row[[paste0(id, "_vintage_date")]] <- x$vintage_date
    label <- c(CPIAUCSL = "CPI_yoy", CPILFESL = "CoreCPI_yoy", PCEPILFE = "CorePCE_yoy")
    if (id %in% names(label)) row[[label[[id]]]] <- x$yoy
  }
  row
})
write_csv(events, "data/macro_at_meetings.csv")

# Target series are effective-date daily records, distinct from announcement dates.
targets <- map(c("DFEDTARL", "DFEDTARU"), function(id) {
  fredr(series_id = id, observation_start = min(meetings) - 2,
    observation_end = max(meetings) + 2) %>%
    select(date, value) %>% rename(!!id := value)
}) %>% reduce(full_join, by = "date") %>%
  rename(target_lower = DFEDTARL, target_upper = DFEDTARU) %>% arrange(date)
write_csv(targets, "data/target_daily.csv")
write_csv(policy_at_meetings(targets, meetings), "data/fomc_rates.csv")
message("Saved point-in-time macro observations and daily target-rate decisions.")
