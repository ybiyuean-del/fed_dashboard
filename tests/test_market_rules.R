source("preprocessing/time_alignment.R", encoding = "UTF-8")
# Exact endpoints, subtraction artifacts, truly directional moves, and missingness.
x <- c(0.05, -0.05, 0.4 - 0.35, 0.35 - 0.4,
       0.05 + 1e-14, -0.05 - 1e-14, 0.049999, -0.049999,
       0.050001, -0.050001, 0, NA_real_)
expected <- c(rep(0, 8), 1, -1, 0, NA_real_)
stopifnot(identical(direction_from_yield(x), expected),
          identical(label_direction(direction_from_yield(x)),
                    c(rep("Neutral", 8), "Hawkish", "Dovish", "Neutral", NA_character_)))
# Both polarities of the previously shadowed overlap preserve both relationships.
combined <- "Yield opposite to text; with next action"
stopifnot(identical(classify_market_role(c("Diverged", "Diverged", "Partial", "Aligned", NA),
  c(1, -1, 1, 1, 1), c(-1, 1, 0, 1, -1), c(-1, 1, -1, -1, -1)),
  c(combined, combined, "Yield opposite to text", "Action aligned", NA_character_)))
# Exhaust the 27 consistent signal/action/yield direction combinations.
for (s in -1:1) for (a in -1:1) for (m in -1:1) {
  align <- if (s == a) "Aligned" else if (s * a == -1) "Diverged" else "Partial"
  role <- classify_market_role(align, s, a, m)
  overlap <- align == "Diverged" && m == -s && m != 0 && m == a
  stopifnot(identical(role == combined, overlap))
}
message("Yield-boundary and overlapping-role regression tests passed.")
