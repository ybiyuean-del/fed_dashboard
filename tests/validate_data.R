d <- read.csv("data/merged_data.csv", na.strings = c("", "NA"))
required <- c("date", "hawk_dove_score", "signal_category", "policy_action",
              "next_policy_action", "next_rate_change", "rate_actual", "rate_change",
              "CoreCPI_yoy", "CorePCE_yoy", "UNRATE", "CPILFESL", "PCEPILFE", "event_note",
              "dgs2_chg", "dgs2_pre5_chg", "dgs2_post1_chg", "dgs2_post5_chg", "dgs2_post10_chg")
stopifnot(all(required %in% names(d)), nrow(d) == 85L, !anyDuplicated(d$date),
          !is.unsorted(as.Date(d$date)), all(abs(d$hawk_dove_score) <= 1),
          all(d$n_hawkish + d$n_dovish + d$n_neutral == d$n_sentences),
          all(abs(d$hawk_dove_score - (d$n_hawkish-d$n_dovish)/d$n_sentences) < 0.0001),
          identical(head(d$next_policy_action, -1), tail(d$policy_action, -1)),
          is.na(tail(d$next_policy_action, 1)))
message("Validated ", nrow(d), " meetings: ", min(d$date), " to ", max(d$date))

scores <- read.csv("data/fomc_scores.csv", na.strings = c("", "NA"))
stopifnot(nrow(scores) == nrow(d), !anyDuplicated(scores$date),
          identical(scores$date, d$date),
          isTRUE(all.equal(scores$hawk_dove_score, d$hawk_dove_score)))

# Economic timing invariants, beyond schema and score checks.
stopifnot(all(d$rate_change == round(100 * (d$target_upper - d$target_upper_before), 6)),
          all(d$policy_action == ifelse(d$rate_change > 0, "hike", ifelse(d$rate_change < 0, "cut", "hold"))),
          all(d$rate_actual == (d$target_lower + d$target_upper) / 2),
          identical(head(d$next_meeting_date, -1), tail(d$date, -1)),
          is.na(tail(d$next_meeting_date, 1)))
for (id in c("CPIAUCSL", "CPILFESL", "PCEPILFE", "UNRATE")) {
  cutoff <- as.Date(d$macro_information_cutoff)
  stopifnot(all(cutoff == as.Date(d$date) - 1),
            all(as.Date(d[[paste0(id, "_known_from")]]) <= cutoff),
            all(as.Date(d[[paste0(id, "_vintage_date")]]) == cutoff),
            all(as.Date(d[[paste0(id, "_observation_date")]]) <= cutoff))
}
for (prefix in c("dgs2", "dgs10")) {
  first <- as.Date(d[[paste0(prefix, "_measurement_date")]])
  previous <- as.Date(d[[paste0(prefix, "_previous_date")]])
  stopifnot(all(first >= as.Date(d$date)), all(previous < as.Date(d$date)))
  for (h in c(1, 5, 10)) stopifnot(all(as.Date(d[[paste0(prefix, "_post", h, "_date")]]) > first, na.rm = TRUE))
}
expect_action <- function(date, action, bp) {
  row <- d[d$date == date, ]
  stopifnot(nrow(row) == 1, row$policy_action == action, row$rate_change == bp)
}
expect_action("2016-01-27", "hold", 0)
expect_action("2020-03-03", "cut", -50)
expect_action("2020-03-15", "cut", -100)
expect_action("2020-04-29", "hold", 0)
expect_action("2022-06-15", "hike", 75)
expect_action("2024-09-18", "cut", -50)
stopifnot(d$CPILFESL_observation_date[d$date == "2022-03-16"] == "2022-02-01",
          d$next_policy_action[d$date == "2020-03-03"] == "cut")
source("tests/test_time_alignment.R")
message("Economic alignment checks passed.")

source("tests/test_market_rules.R")
