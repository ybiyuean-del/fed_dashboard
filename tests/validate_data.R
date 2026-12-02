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
