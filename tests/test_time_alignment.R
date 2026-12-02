source("preprocessing/time_alignment.R")
# A March observation is not available until April. A later revision is also excluded.
v <- data.frame(series_id = "TEST", date = as.Date(c("2021-02-01", "2022-01-01", "2022-02-01", "2022-02-01", "2022-03-01")),
  value = c(100, 105, 110, 999, 120),
  realtime_start = as.Date(c("2021-03-10", "2022-02-10", "2022-03-10", "2022-05-10", "2022-04-12")),
  realtime_end = as.Date(c("2022-12-31", "2022-12-31", "2022-05-09", "2022-12-31", "2022-12-31")))
x <- macro_as_of(v, as.Date("2022-03-16"), "TEST")
stopifnot(x$value == 110, x$observation_date == as.Date("2022-02-01"), abs(x$yoy - 10) < 1e-8)
# The conservative prior-day cutoff also excludes a release on the meeting date.
x <- macro_as_of(v, as.Date("2022-03-10"), "TEST")
stopifnot(x$value == 105)
# Two decisions in one month remain distinct; an April hold is not a delayed cut.
dates <- seq(as.Date("2020-03-01"), as.Date("2020-04-30"), by = "day")
upper <- ifelse(dates < as.Date("2020-03-04"), 1.75,
         ifelse(dates < as.Date("2020-03-16"), 1.25, 0.25))
r <- policy_at_meetings(data.frame(date = dates, target_lower = upper - 0.25, target_upper = upper),
                       as.Date(c("2020-03-03", "2020-03-15", "2020-04-29")))
stopifnot(identical(r$policy_action, c("cut", "cut", "hold")), identical(r$rate_change, c(-50, -100, 0)))
# A Sunday statement maps to Monday; the subsequent one-step window ends Tuesday.
y <- data.frame(date = as.Date(c("2020-03-13", "2020-03-16", "2020-03-17")), value = c(0.49, 0.36, 0.31))
w <- market_windows(y, as.Date("2020-03-15"), "dgs2")
stopifnot(w$dgs2_previous_date == as.Date("2020-03-13"), w$dgs2_measurement_date == as.Date("2020-03-16"),
          w$dgs2_post1_date == as.Date("2020-03-17"), abs(w$dgs2_chg + 0.13) < 1e-8,
          abs(w$dgs2_post1_chg + 0.05) < 1e-8, is.na(w$dgs2_post5_chg))
message("Historical-release, same-month decision and weekend-window regression tests passed.")
