# Shared date-alignment rules. No downloads or side effects.
macro_as_of <- function(vintages, meeting_date, series) {
  cutoff <- as.Date(meeting_date) - 1L
  known <- vintages[vintages$series_id == series &
    vintages$realtime_start <= cutoff & vintages$realtime_end >= cutoff &
    vintages$date <= cutoff & !is.na(vintages$value), ]
  if (!nrow(known)) stop("No historical macro data for ", series, " at ", cutoff)
  if (anyDuplicated(known$date)) stop("Overlapping macro vintages for ", series)
  latest <- known[which.max(known$date), ]
  lag_date <- seq(latest$date, by = "-1 year", length.out = 2)[2]
  prior <- known$value[known$date == lag_date]
  list(value = latest$value, observation_date = latest$date,
       known_from = latest$realtime_start, vintage_date = cutoff,
       yoy = if (length(prior) == 1 && prior != 0) (latest$value / prior - 1) * 100 else NA_real_)
}

policy_at_meetings <- function(targets, meeting_dates) {
  targets <- targets[order(targets$date), ]
  if (anyDuplicated(targets$date)) stop("Duplicate target-rate dates")
  changes <- targets$date[c(FALSE, abs(diff(targets$target_upper)) > 1e-8 |
                                      abs(diff(targets$target_lower)) > 1e-8)]
  covered <- changes[changes >= min(meeting_dates) & changes <= max(meeting_dates) + 1]
  # Explicitly attribute an effective-date change only to a statement on that
  # date or the preceding calendar day. Fail if any change cannot be attributed.
  matches <- vapply(covered, function(e) sum(meeting_dates %in% c(e, e - 1)), integer(1))
  if (any(matches != 1)) stop("Target changes outside unambiguous announcement windows")
  rows <- lapply(seq_along(meeting_dates), function(i) {
    d <- meeting_dates[i]
    pre <- targets[match(d - 1, targets$date), ]
    post <- targets[match(d + 1, targets$date), ]
    if (anyNA(c(pre$target_lower, pre$target_upper, post$target_lower, post$target_upper)))
      stop("Missing target range around ", d)
    delta <- round(100 * (post$target_upper - pre$target_upper), 6)
    if (abs(delta - 100 * (post$target_lower - pre$target_lower)) > 1e-6)
      stop("Asymmetric target-range movement at ", d)
    effective <- changes[changes >= d & changes <= d + 1]
    if (length(effective) > 1) stop("Multiple target changes around ", d)
    data.frame(date = d, policy_before_date = d - 1, policy_after_date = d + 1,
      policy_effective_date = if (length(effective)) effective else as.Date(NA),
      target_lower_before = pre$target_lower, target_upper_before = pre$target_upper,
      target_lower = post$target_lower, target_upper = post$target_upper,
      rate_actual = (post$target_lower + post$target_upper) / 2,
      rate_change = delta, policy_action = if (delta > 0) "hike" else if (delta < 0) "cut" else "hold",
      policy_source = "FRED DFEDTARL/DFEDTARU (effective daily target range)")
  })
  dplyr::bind_rows(rows)
}

market_windows <- function(series, meeting_dates, prefix) {
  series <- series[!is.na(series$value), ]
  series <- series[order(series$date), ]
  if (anyDuplicated(series$date)) stop("Duplicate yield dates")
  value_at <- function(i) if (is.na(i) || i < 1 || i > nrow(series)) NA_real_ else series$value[i]
  date_at <- function(i) if (is.na(i) || i < 1 || i > nrow(series)) as.Date(NA) else series$date[i]
  dplyr::bind_rows(lapply(seq_along(meeting_dates), function(j) {
    d <- meeting_dates[j]
    i <- which(series$date >= d)[1]
    row <- data.frame(date = d)
    row[[paste0(prefix, "_measurement_date")]] <- date_at(i)
    row[[paste0(prefix, "_previous_date")]] <- date_at(i - 1)
    row[[paste0(prefix, "_chg")]] <- value_at(i) - value_at(i - 1)
    row[[paste0(prefix, "_pre5_chg")]] <- value_at(i - 1) - value_at(i - 6)
    row[[paste0(prefix, "_pre5_start_date")]] <- date_at(i - 6)
    row[[paste0(prefix, "_pre5_end_date")]] <- date_at(i - 1)
    for (h in c(1L, 5L, 10L)) {
      row[[paste0(prefix, "_post", h, "_chg")]] <- value_at(i + h) - value_at(i)
      row[[paste0(prefix, "_post", h, "_date")]] <- date_at(i + h)
    }
    row
  }))
}

# Shared yield-direction rules. Units are percentage points, not basis points.
# 1e-10 pp = 1e-8 bp: numerical noise at +/-5 bp remains neutral.
direction_from_yield <- function(x, threshold = 0.05, tolerance = 1e-10) {
  stopifnot(length(threshold) == 1L, is.finite(threshold), threshold >= 0,
            length(tolerance) == 1L, is.finite(tolerance), tolerance >= 0)
  dplyr::case_when(
    is.na(x) ~ NA_real_,
    x > threshold + tolerance ~ 1,
    x < -threshold - tolerance ~ -1,
    TRUE ~ 0
  )
}

label_direction <- function(x) {
  dplyr::case_when(x == 1 ~ "Hawkish", x == -1 ~ "Dovish",
                  x == 0 ~ "Neutral", TRUE ~ NA_character_)
}

classify_market_role <- function(alignment, signal_dir, action_dir, market_dir) {
  dplyr::case_when(
    is.na(alignment) | is.na(signal_dir) | is.na(action_dir) | is.na(market_dir) ~ NA_character_,
    alignment == "Aligned" ~ "Action aligned",
    signal_dir == 0 ~ "Neutral text signal",
    alignment == "Partial" & action_dir == 0 & market_dir == signal_dir ~ "Yield with text; next action hold",
    alignment == "Partial" & action_dir == 0 & market_dir == 0 ~ "Yield within 5 bp; next action hold",
    alignment == "Diverged" & market_dir == -signal_dir & market_dir != 0 &
      market_dir == action_dir & action_dir != 0 ~ "Yield opposite to text; with next action",
    market_dir == -signal_dir & market_dir != 0 ~ "Yield opposite to text",
    alignment == "Diverged" & market_dir == action_dir & action_dir != 0 ~ "Yield with next action",
    market_dir == signal_dir ~ "Yield with text",
    TRUE ~ "Other direction pattern"
  )
}
