# =============================================================================
# Fed Communication Tracker
# =============================================================================

library(shiny)
library(bslib)
library(plotly)
library(tidyverse)
library(lubridate)
library(DT)

# =============================================================================
# Data
# =============================================================================

data_path <- file.path("data", "merged_data.csv")
if (!file.exists(data_path)) {
  stop(
    "Data file not found. Keep app.R in the project root with data/merged_data.csv.",
    call. = FALSE
  )
}

df_raw <- read_csv(data_path, show_col_types = FALSE)

optional_numeric <- c(
  "CoreCPI_forward_base", "CorePCE_forward_base", "UNRATE_forward_base",
  "CoreCPI_fwd3", "CoreCPI_fwd6", "CoreCPI_fwd12",
  "CorePCE_fwd3", "CorePCE_fwd6", "CorePCE_fwd12",
  "UNRATE_fwd3", "UNRATE_fwd6", "UNRATE_fwd12",
  "dot_thisyr", "dot_nextyear", "dot_longerrun", "dot_implied_change",
  "dgs2_chg", "dgs10_chg", "term_spread_chg",
  "dgs2_pre5_chg", "dgs2_post1_chg", "dgs2_post5_chg", "dgs2_post10_chg",
  "dgs10_pre5_chg", "dgs10_post1_chg", "dgs10_post5_chg", "dgs10_post10_chg",
  "signal_direction", "next_action_direction",
  "market_direction_same_day", "market_direction_pre5", "market_direction_post5"
)

optional_char <- c(
  "mkt_reaction", "market_reaction_same_day", "market_reaction_pre5",
  "market_reaction_post5", "market_mediation_role"
)

for (col in optional_numeric) {
  if (!col %in% names(df_raw)) {
    df_raw[[col]] <- NA_real_
  } else {
    df_raw[[col]] <- suppressWarnings(as.numeric(as.character(df_raw[[col]])))
  }
}

for (col in optional_char) {
  if (!col %in% names(df_raw)) {
    df_raw[[col]] <- NA_character_
  }
}

df <- df_raw %>%
  mutate(
    date = as.Date(date),
    monetary_regime = case_when(
      date < as.Date("2015-12-01") ~ "Near-zero pre-liftoff",
      date >= as.Date("2015-12-01") & date <= as.Date("2018-12-31") ~ "2015-18 tightening",
      date >= as.Date("2019-01-01") & date <= as.Date("2020-02-29") ~ "2019 late-cycle easing",
      date >= as.Date("2020-03-01") & date <= as.Date("2021-12-31") ~ "Pandemic near-zero",
      date >= as.Date("2022-01-01") & date <= as.Date("2023-07-31") ~ "2022-23 high-inflation tightening",
      date >= as.Date("2023-08-01") & date < as.Date("2024-09-01") ~ "Restrictive hold / disinflation",
      date >= as.Date("2024-09-01") ~ "2024-25 easing cycle",
      TRUE ~ NA_character_
    ),
    signal_category = factor(signal_category, levels = c("Hawkish", "Neutral", "Dovish")),
    policy_action = factor(policy_action, levels = c("hike", "hold", "cut")),
    next_policy_action = factor(next_policy_action, levels = c("hike", "hold", "cut")),
    mkt_reaction = factor(mkt_reaction, levels = c("Hawkish", "Neutral", "Dovish")),
    alignment = case_when(
      signal_category == "Hawkish" & next_policy_action == "hike" ~ "Aligned",
      signal_category == "Dovish" & next_policy_action == "cut" ~ "Aligned",
      signal_category == "Neutral" & next_policy_action == "hold" ~ "Aligned",
      signal_category == "Hawkish" & next_policy_action == "cut" ~ "Diverged",
      signal_category == "Dovish" & next_policy_action == "hike" ~ "Diverged",
      is.na(next_policy_action) ~ NA_character_,
      TRUE ~ "Partial"
    ),
    action_direction = case_when(
      next_policy_action == "hike" ~ 1,
      next_policy_action == "hold" ~ 0,
      next_policy_action == "cut" ~ -1,
      TRUE ~ NA_real_
    ),
    divergence_score = hawk_dove_score * (-action_direction),
    signal_direction = case_when(
      signal_category == "Hawkish" ~ 1,
      signal_category == "Dovish" ~ -1,
      signal_category == "Neutral" ~ 0,
      TRUE ~ NA_real_
    ),
    next_action_direction = action_direction,
    market_direction_same_day = case_when(
      is.na(dgs2_chg) ~ NA_real_,
      dgs2_chg > 0.05 ~ 1,
      dgs2_chg < -0.05 ~ -1,
      TRUE ~ 0
    ),
    market_reaction_same_day = case_when(
      market_direction_same_day == 1 ~ "Hawkish",
      market_direction_same_day == -1 ~ "Dovish",
      market_direction_same_day == 0 ~ "Neutral",
      TRUE ~ NA_character_
    ),
    CoreCPI_fwd_pct3 = if_else(!is.na(CoreCPI_forward_base) & CoreCPI_forward_base != 0, CoreCPI_fwd3 / CoreCPI_forward_base * 100, NA_real_),
    CoreCPI_fwd_pct6 = if_else(!is.na(CoreCPI_forward_base) & CoreCPI_forward_base != 0, CoreCPI_fwd6 / CoreCPI_forward_base * 100, NA_real_),
    CoreCPI_fwd_pct12 = if_else(!is.na(CoreCPI_forward_base) & CoreCPI_forward_base != 0, CoreCPI_fwd12 / CoreCPI_forward_base * 100, NA_real_),
    CorePCE_fwd_pct3 = if_else(!is.na(CorePCE_forward_base) & CorePCE_forward_base != 0, CorePCE_fwd3 / CorePCE_forward_base * 100, NA_real_),
    CorePCE_fwd_pct6 = if_else(!is.na(CorePCE_forward_base) & CorePCE_forward_base != 0, CorePCE_fwd6 / CorePCE_forward_base * 100, NA_real_),
    CorePCE_fwd_pct12 = if_else(!is.na(CorePCE_forward_base) & CorePCE_forward_base != 0, CorePCE_fwd12 / CorePCE_forward_base * 100, NA_real_),
    market_mediation_role = case_when(
      is.na(alignment) | is.na(signal_direction) |
        is.na(next_action_direction) | is.na(market_direction_same_day) ~ NA_character_,
      alignment == "Aligned" ~ "Action aligned",
      signal_direction == 0 ~ "Neutral text signal",
      alignment == "Partial" & next_action_direction == 0 &
        market_direction_same_day == signal_direction ~ "Yield with text; next action hold",
      alignment == "Partial" & next_action_direction == 0 &
        market_direction_same_day == 0 ~ "Yield within 5 bp; next action hold",
      market_direction_same_day == -signal_direction &
        market_direction_same_day != 0 ~ "Yield opposite to text",
      alignment == "Diverged" & market_direction_same_day == next_action_direction &
        next_action_direction != 0 ~ "Yield with next action",
      market_direction_same_day == signal_direction ~ "Yield with text",
      TRUE ~ "Other direction pattern"
    )
  )

COLORS <- list(
  hawkish = "#C0392B",
  neutral = "#888888",
  dovish = "#2471A3",
  hike = "#C0392B",
  hold = "#E67E22",
  cut = "#1E8449",
  macro = "#8E44AD",
  aligned = "#1E8449",
  partial = "#E67E22",
  diverged = "#C0392B",
  bg = "#FAFAFA",
  accent = "#1F3864"
)

MACRO_CHOICES <- c(
  "Core CPI, YoY percent" = "CoreCPI_yoy",
  "Core PCE, YoY percent" = "CorePCE_yoy",
  "Unemployment Rate, percent" = "UNRATE",
  "Post-decision target midpoint, percent" = "rate_actual"
)

MARKET_WINDOW_CHOICES <- c(
  "Pre 5 trading days" = "dgs2_pre5_chg",
  "Announcement-window daily change" = "dgs2_chg",
  "After first observation: 1 trading day" = "dgs2_post1_chg",
  "After first observation: 5 trading days" = "dgs2_post5_chg",
  "After first observation: 10 trading days" = "dgs2_post10_chg"
)

REGIME_CHOICES <- c("All regimes", sort(unique(na.omit(df$monetary_regime))))

date_range <- range(df$date, na.rm = TRUE)

DATA_SOURCE_NOTE <- paste(
  "Data sources: Federal Reserve FOMC post-meeting statements, FRED Economic Data,",
  "ALFRED macro vintages through the prior calendar day, daily target ranges, and saved FOMC-RoBERTa classification."
)

fmt_date <- function(x) {
  format(as.Date(x), "%Y-%m-%d")
}

signal_color <- function(sig) {
  case_when(
    sig == "Hawkish" ~ COLORS$hawkish,
    sig == "Neutral" ~ COLORS$neutral,
    sig == "Dovish" ~ COLORS$dovish,
    TRUE ~ "#AAAAAA"
  )
}

market_color <- function(rxn) {
  case_when(
    rxn == "Hawkish" ~ COLORS$hawkish,
    rxn == "Neutral" ~ COLORS$neutral,
    rxn == "Dovish" ~ COLORS$dovish,
    TRUE ~ "#AAAAAA"
  )
}

classify_market_window <- function(x) {
  case_when(
    is.na(x) ~ NA_character_,
    x > 0.05 ~ "Hawkish",
    x < -0.05 ~ "Dovish",
    TRUE ~ "Neutral"
  )
}

panel_header <- function(text, icon_name = NULL) {
  card_header(
    style = "background:#1F3864;color:white;font-weight:700;font-size:14px;",
    if (!is.null(icon_name)) tagList(icon(icon_name), " "), text
  )
}

stat_box_ui <- function(value, color, label) {
  tags$div(
    style = paste0("text-align:center;padding:8px;border-top:3px solid ", color, ";"),
    tags$div(style = paste0("font-size:22px;font-weight:700;color:", color, ";"), value),
    tags$div(style = "font-size:11px;color:#555;margin-top:2px;", label)
  )
}

info_card <- function(title, text, color = "#1F3864") {
  card(
    style = paste0("border-left:4px solid ", color, ";"),
    card_body(style = "font-size:13px;line-height:1.65;color:#333;", tags$b(title), " ", text)
  )
}

reading_note <- function(...) {
  # Reading notes are now surfaced in the sidebar (see sidebar_sections$how_read).
  # This function is retained for backward compatibility but renders nothing.
  NULL
}

# chart_note: two-argument version preferred
# chart_note(measures = "what it measures", interpret = "how to judge")
chart_note <- function(..., measures = NULL, interpret = NULL) {
  if (!is.null(measures) || !is.null(interpret)) {
    tagList(
      if (!is.null(measures)) tags$div(
        style = "font-size:12px;color:#333;font-weight:600;margin-bottom:3px;",
        tags$span(style="color:#1F3864;margin-right:4px;", "*"),
        measures
      ),
      if (!is.null(interpret)) tags$div(
        style = "font-size:12px;color:#666;margin-bottom:10px;line-height:1.65;",
        tags$span(style="color:#E67E22;margin-right:4px;", "*"),
        interpret
      )
    )
  } else {
    tags$div(style = "font-size:12px;color:#555;margin-bottom:10px;line-height:1.65;", ...)
  }
}

legend_dot <- function(color, label) {
  tags$span(
    style = "white-space:nowrap;font-size:13px;color:#333;",
    tags$span(style = paste0(
      "display:inline-block;width:10px;height:10px;border-radius:50%;",
      "background:", color, ";margin-right:5px;vertical-align:middle;"
    )),
    label
  )
}

source_note_ui <- function() {
  tags$div(
    style = "margin-top:14px;padding-top:12px;border-top:1px solid #BCC6D4;",
    tags$div(
      style = "font-size:11px;font-weight:700;color:#1F3864;text-transform:uppercase;letter-spacing:.06em;margin-bottom:5px;",
      "Data sources"
    ),
    tags$div(
      style = "font-size:12px;color:#444;line-height:1.65;",
      DATA_SOURCE_NOTE
    )
  )
}

`%||%` <- function(a, b) if (!is.null(a)) a else b

# sidebar_sections: named list with elements:
#   $purpose  - what the page measures (1-2 sentences)
#   $how_read - how to interpret results (2-3 sentences)
#   $controls - any extra control-specific notes (optional)
scroll_page <- function(id, extra = NULL, sidebar_sections = list(), ...) {
  sidebar_content <- tagList(
    tags$div(
      style = "font-size:13px;font-weight:700;color:#1F3864;margin-bottom:14px;letter-spacing:.03em;",
      "FILTER CONTROLS"
    ),
    dateRangeInput(
      id, "Time Period",
      start = date_range[1], end = date_range[2],
      min = date_range[1], max = date_range[2],
      format = "yyyy-mm-dd", language = "en"
    ),
    extra
  )

  # Append structured sidebar sections
  if (length(sidebar_sections) > 0) {
    sidebar_content <- tagList(
      sidebar_content,
      hr(style = "border-color:#BCC6D4;margin:14px 0 10px 0;")
    )
    section_labels <- list(
      purpose  = "What this page shows",
      how_read = "How to read",
      controls = "Control guide"
    )
    for (key in names(sidebar_sections)) {
      label <- section_labels[[key]] %||% key
      sidebar_content <- tagList(
        sidebar_content,
        tags$div(
          style = "margin-bottom:12px;",
          tags$div(
            style = "font-size:11px;font-weight:700;color:#1F3864;text-transform:uppercase;letter-spacing:.06em;margin-bottom:5px;",
            label
          ),
          tags$div(
            style = "font-size:12px;color:#444;line-height:1.75;",
            sidebar_sections[[key]]
          )
        )
      )
    }
  }

  sidebar_content <- tagList(sidebar_content, source_note_ui())

  tags$div(
    style = "display:flex;height:calc(100vh - 62px);overflow:hidden;background:#F9FAFB;",
    tags$aside(
      style = paste(
        "width:292px;min-width:292px;overflow-y:auto;",
        "background:#EEF2F7;padding:22px 18px;border-right:1px solid #D9E0EA;"
      ),
      sidebar_content
    ),
    tags$main(
      style = "flex:1;overflow-y:auto;padding:24px 28px 44px 28px;",
      ...
    )
  )
}

sidebar_base <- function(id, extra = NULL) {
  sidebar(
    width = 270,
    bg = "#EEF2F7",
    tags$div(
      style = "font-size:13px;font-weight:700;color:#1F3864;margin-bottom:14px;letter-spacing:.03em;",
      "FILTER CONTROLS"
    ),
    dateRangeInput(
      id, "Time Period",
      start = date_range[1], end = date_range[2],
      min = date_range[1], max = date_range[2],
      format = "yyyy-mm-dd", language = "en"
    ),
    extra,
    hr(style = "border-color:#BCC6D4;margin:14px 0 10px 0;"),

    tags$div(style = "margin-bottom:12px;",
      tags$div(style = "font-size:11px;font-weight:700;color:#1F3864;text-transform:uppercase;letter-spacing:.06em;margin-bottom:5px;",
        "What this page shows"),
      tags$div(style = "font-size:12px;color:#444;line-height:1.75;",
        "Each FOMC statement plotted as a hawk/dove score over time,",
        " with a selectable macro variable overlaid on the right axis.",
        tags$br(), tags$br(),
        tags$span(style="display:inline-block;width:10px;height:10px;border-radius:50%;background:#C0392B;margin-right:4px;vertical-align:middle;"),
        tags$span(style="font-size:12px;color:#444;", "Hawkish"), "  ",
        tags$span(style="display:inline-block;width:10px;height:10px;border-radius:50%;background:#888888;margin-right:4px;vertical-align:middle;"),
        tags$span(style="font-size:12px;color:#444;", "Neutral"), "  ",
        tags$span(style="display:inline-block;width:10px;height:10px;border-radius:50%;background:#2471A3;margin-right:4px;vertical-align:middle;"),
        tags$span(style="font-size:12px;color:#444;", "Dovish")
      )
    ),

    tags$div(style = "margin-bottom:12px;",
      tags$div(style = "font-size:11px;font-weight:700;color:#1F3864;text-transform:uppercase;letter-spacing:.06em;margin-bottom:5px;",
        "How to read"),
      tags$div(style = "font-size:12px;color:#444;line-height:1.75;",
        "If the score turns ", tags$b("before"), " the macro line, the Fed may have been communicating ahead of conditions.",
        tags$br(), tags$br(),
        "If the score moves ", tags$b("after"), " the macro line, the Fed was reacting to realized data."
      )
    ),

    tags$div(
      tags$div(style = "font-size:11px;font-weight:700;color:#1F3864;text-transform:uppercase;letter-spacing:.06em;margin-bottom:5px;",
        "Score definition"),
      tags$div(style = "font-size:12px;color:#444;line-height:1.75;",
        "(hawkish - dovish sentences) / total sentences",
        tags$br(),
        "Range: -1 (fully dovish) to +1 (fully hawkish)"
      )
    ),
    source_note_ui()
  )
}

# =============================================================================
# UI
# =============================================================================

ui <- page_navbar(
  title = tags$span(
    style = "font-weight:700;letter-spacing:.06em;font-size:15px;",
    "FED COMMUNICATION TRACKER"
  ),
  theme = bs_theme(
    version = 5,
    bootswatch = "flatly",
    primary = "#1F3864",
    base_font = font_google("Source Sans Pro")
  ),
  bg = "#1F3864",
  header = tags$head(
    tags$style(HTML("
      .navbar .nav-link {
        border-radius: 6px;
        margin: 0 3px;
        padding: 6px 14px !important;
        color: rgba(255, 255, 255, 0.82) !important;
        white-space: nowrap;
      }
      .navbar .nav-link:hover {
        color: #FFFFFF !important;
        background: rgba(255, 255, 255, 0.12) !important;
      }
      .navbar .nav-link.active,
      .navbar .nav-item.show .nav-link {
        color: #1F3864 !important;
        background: #FFFFFF !important;
        font-weight: 600;
      }
      .navbar-nav {
        gap: 2px;
      }
      .navbar { padding-top: 6px; padding-bottom: 6px; }
    "))
  ),

  nav_panel(
    title = tagList(icon("chart-line"), " Timeline"),
    value = "p1",
    layout_sidebar(
      sidebar = sidebar_base(
        "date_range",
        selectInput("macro_var", "Macro Overlay Variable", choices = MACRO_CHOICES,
                    selected = "CoreCPI_yoy")
      ),
      info_card(
        "Hawk/Dove Signal Over Time.",
        paste(
          "Each point is one FOMC statement. The vertical axis shows the net hawk/dove score.",
          "The dashed macro line uses the right axis, so this page helps compare Fed tone with inflation,",
          "unemployment, or the policy rate over time. Macro values were available by the prior calendar day; the policy-rate overlay is the post-decision target midpoint."
        )
      ),
      card(
        panel_header("Hawk/Dove Signal and Macro Conditions", "chart-line"),
        card_body(
          tags$div(
            style = "display:flex;gap:16px;flex-wrap:wrap;align-items:center;margin-bottom:10px;font-size:13px;",
            legend_dot(COLORS$hawkish, "Hawkish"),
            legend_dot(COLORS$neutral, "Neutral"),
            legend_dot(COLORS$dovish, "Dovish"),
            tags$span(style=paste0("color:", COLORS$macro, ";font-style:italic;font-size:12px;"),
              "-- Macro overlay (right axis)")
          ),
          plotlyOutput("plot_timeline", height = "430px")
        )
      )

    )
  ),

  nav_panel(
    title = tagList(icon("arrows-left-right"), " Signal vs. Action"),
    value = "p3",
    scroll_page(
      "date_range_34",
      sidebar_sections = list(
        purpose = "Compare statement tone with the official target-range decision at the next sampled meeting, including emergency meetings. Counts describe association; they are not an out-of-sample prediction test.",
        how_read = tagList(
          "Read counts within each model-signal group. Aligned pairs are Hawkish/Hike, Dovish/Cut and Neutral/Hold. The percentages use only meetings with an observed next decision; they describe this sample rather than validated predictive accuracy.",
          tags$br(), tags$br(),
          "The alignment-rate boxes summarize the same idea as percentages, so use them as the quick takeaway and the bar chart as the detail."
        )
      ),
      info_card(
        "Communication and the Next Policy Action.",
        paste(
          "This page compares current communication with the next sampled FOMC target-range decision.",
          "Next action is dated explicitly and includes emergency meetings. The final meeting has no observed next action in this sample.",
          "Alignment rates describe this sample and do not establish forecast accuracy or causation."
        )
      ),
      card(
        panel_header("Next Action by Signal Category", "chart-bar"),
        card_body(
          chart_note(
            measures = "Bar height = number of FOMC meetings with that signal-to-action pair. Three bars within each signal category correspond to the three possible next actions.",
            interpret = "Compare counts within each signal category. The bars describe the following sampled decision, including holds; they are not a calibrated forecast or a causal test."
          ),
          plotlyOutput("plot_signal_action", height = "520px")
        )
      ),

      card(
        panel_header("Directional Alignment Rates", "percent"),
        card_body(
          layout_columns(
            col_widths = c(4, 4, 4),
            uiOutput("stat_hawkish_hike"),
            uiOutput("stat_dovish_cut"),
            uiOutput("stat_overall_align")
          )
        )
      )

    )
  ),

  nav_panel(
    title = tagList(icon("triangle-exclamation"), " Divergence Events"),
    value = "p4",
    scroll_page(
      "date_range_34b",
      sidebar_sections = list(
        purpose = tagList(
          "Meetings with an observed next decision, initially ranked by the directional divergence score. Holds and neutral text have a score of zero even when classified as Partial.",
          tags$br(), tags$br(),
          tags$b("Category is based only on text + action:"), tags$br(),
          tags$span(style="color:#C0392B;font-weight:600;", "* Hawkish -> Hike"),
          " = ", tags$span(style="color:#1E8449;font-weight:600;", "Aligned"), tags$br(),
          tags$span(style="color:#2471A3;font-weight:600;", "* Dovish -> Cut"),
          " = ", tags$span(style="color:#1E8449;font-weight:600;", "Aligned"), tags$br(),
          tags$span(style="color:#888;font-weight:600;", "* Neutral -> Hold"),
          " = ", tags$span(style="color:#1E8449;font-weight:600;", "Aligned"), tags$br(),
          tags$span(style="color:#333;", "Directional signal -> Hold, or Neutral -> Hike/Cut"),
          " = ", tags$span(style="color:#E67E22;font-weight:600;", "Partial"), tags$br(),
          tags$span(style="color:#333;", "Opposite direction"),
          " = ", tags$span(style="color:#C0392B;font-weight:600;", "Diverged"), tags$br(), tags$br(),
          tags$b("Yield Pattern is separate:"), tags$br(),
          "Compares the daily yield window with text and the next action. These direction patterns do not explain causes and do not affect the Category."
        ),
        how_read = tagList(
          tags$b("Yield within 5 bp; next action hold"), ": the daily yield change is within +/-5 bp and the next decision is hold.", tags$br(),
          tags$b("Yield opposite to text"), ": the daily yield change has the opposite direction to the text.", tags$br(),
          tags$b("Yield with text; next action hold"), ": the daily yield change follows the text direction and the next decision is hold.", tags$br(),
          tags$b("Divergence Score"), ": positive = rhetoric and action oppose each other.", tags$br(), tags$br(),
          "Threshold: |yield change| > 0.05 pp = directional market reaction."
        )
      ),
      info_card(
        "Communication-Action Divergence.",
        paste(
          "This table highlights meetings where the text signal and the next policy action do not cleanly line up.",
          "The yield-pattern column describes the direction of daily 2-year yield changes alongside that gap.",
          "Daily data cannot establish why the Fed acted or isolate a causal market response to the statement."
        ),
        COLORS$diverged
      ),
      card(
        panel_header("Signal-to-Action Table - With Daily Yield Patterns", "table"),
        card_body(DTOutput("table_divergence"), style = "min-height:520px;")
      ),
      card(
        panel_header("Period Summary Statistics", "chart-pie"),
        card_body(uiOutput("summary_stats"))
      )

    )
  ),

  nav_panel(
    title = tagList(icon("chart-area"), " Market Reaction"),
    value = "p5",
    tags$div(
      style = "display:flex;height:calc(100vh - 62px);overflow:hidden;background:#F9FAFB;",
      tags$aside(
        style = paste(
          "width:292px;min-width:292px;overflow-y:auto;",
          "background:#EEF2F7;padding:22px 18px;border-right:1px solid #D9E0EA;"
        ),
        tags$div(
          style = "font-size:13px;font-weight:700;color:#1F3864;margin-bottom:14px;letter-spacing:.03em;",
          "FILTER CONTROLS"
        ),
        dateRangeInput(
          "date_range_5b", "Time Period",
          start = date_range[1], end = date_range[2],
          min = date_range[1], max = date_range[2],
          format = "yyyy-mm-dd", language = "en"
        ),
        selectInput("market_window", "Reaction Window",
                    choices = MARKET_WINDOW_CHOICES, selected = "dgs2_chg"),
        selectInput("market_regime", "Policy Cycle Regime",
                    choices = REGIME_CHOICES, selected = "All regimes"),
        hr(style = "border-color:#BCC6D4;margin:14px 0 10px 0;"),
        tags$div(
          style = "margin-bottom:12px;",
          tags$div(style="font-size:11px;font-weight:700;color:#1F3864;text-transform:uppercase;letter-spacing:.06em;margin-bottom:5px;",
            "What this page shows"),
          tags$div(style="font-size:12px;color:#444;line-height:1.75;",
            "Whether 2-year Treasury yield movements around each FOMC statement align with the text hawk/dove signal - and whether that alignment depends on the timing window or the policy-cycle regime."
          )
        ),
        tags$div(
          style = "margin-bottom:12px;",
          tags$div(style="font-size:11px;font-weight:700;color:#1F3864;text-transform:uppercase;letter-spacing:.06em;margin-bottom:5px;",
            "How to read"),
          tags$div(style="font-size:12px;color:#444;line-height:1.75;",
            tagList(
              tags$b("Bar chart"), ": color shows the text signal; bar direction shows whether the 2-year yield rose or fell in the selected window.", tags$br(), tags$br(),
              tags$b("Agreement table"), ": diagonal cells mean the model signal and market reaction point in the same direction. Off-diagonal cells show disagreement."
            )
          )
        ),
        tags$div(
          style = "margin-bottom:4px;",
          tags$div(style="font-size:11px;font-weight:700;color:#1F3864;text-transform:uppercase;letter-spacing:.06em;margin-bottom:5px;",
            "Control guide"),
          tags$div(style="font-size:12px;color:#444;line-height:1.75;",
            tagList(
              tags$b("Pre 5"), " = five trading-observation steps ending before the announcement.", tags$br(),
              tags$b("Announcement window"), " = previous observation to first observation on/after the announcement; includes pre-announcement movement.", tags$br(),
              tags$b("Post 1/5/10"), " = changes after the first on/after-announcement observation; excludes the announcement window."
            )
          )
        ),
        source_note_ui()
      ),
      tags$main(
        style = "flex:1;overflow-y:auto;padding:24px 28px 44px 28px;",
        info_card(
          "Treasury Yield Reaction Windows.",
          paste(
            "Use the window selector to compare pre-announcement, announcement-window, and later daily changes.",
            "Use the regime filter to compare market reactions within a consistent policy-cycle environment.",
            "Non-trading-day announcements map to the next available observation. Later windows start at that observation.",
            "In the timeline, color shows the model's Fed communication signal; the bar height and sign show the market yield move.",
            "Market moves may reflect the current policy action as well as forward-looking statement tone."
          )
        ),
        card(
          panel_header("2-Year Treasury Yield Reaction by Model Signal", "chart-bar"),
          card_body(
            tags$div(
              style = "display:flex;gap:16px;flex-wrap:wrap;align-items:center;margin-bottom:8px;",
              legend_dot("#C0392B", "Hawkish signal"),
              legend_dot("#888888", "Neutral signal"),
              legend_dot("#2471A3", "Dovish signal"),
              tags$span(style = "font-size:12px;color:#555;font-style:italic;",
                "Bar height = 2-year yield change in selected window")
            ),
            chart_note(
              interpret = "Read the selected window first. The announcement window spans the previous observation to the first observation on/after the statement, including pre-announcement movement. Later windows exclude that initial change. Daily changes cannot isolate an announcement surprise. A positive bar means 2-year yields rose; a negative bar means yields fell. Other news, current policy decisions and prior expectations can also affect daily yields."
            ),
            plotlyOutput("plot_mkt_timeline", height = "560px")
          )
        ),

        card(
          panel_header("Model Signal vs. Market Reaction - Agreement Matrix", "table-cells"),
          card_body(
            tags$div(
              style = "display:flex;gap:20px;flex-wrap:wrap;align-items:center;margin-bottom:8px;",
              tags$span(style="font-size:12px;color:#555;font-weight:600;", "Rows = Model signal:"),
              legend_dot("#C0392B", "Hawkish"),
              legend_dot("#888888", "Neutral"),
              legend_dot("#2471A3", "Dovish"),
              tags$span(style="font-size:12px;color:#aaa;", "|"),
              tags$span(style="font-size:12px;color:#555;font-weight:600;", "Columns = Market reaction (same scheme)")
            ),
            chart_note(
              interpret = "Diagonal cells = model and market agree. Off-diagonal = disagreement. Off-diagonal counts describe direction mismatches in the chosen daily window; they do not isolate market interpretation of the statement."
            ),
            tableOutput("table_agreement")
          )
        )

      )
    )
  )

)

# =============================================================================
# Server
# =============================================================================

server <- function(input, output, session) {

  df_1 <- reactive({
    df %>% filter(date >= input$date_range[1], date <= input$date_range[2])
  })

  df_34 <- reactive({
    df %>% filter(date >= input$date_range_34[1], date <= input$date_range_34[2])
  })

  df_34b <- reactive({
    df %>% filter(date >= input$date_range_34b[1], date <= input$date_range_34b[2])
  })

  output$plot_timeline <- renderPlotly({
    d <- df_1() %>% arrange(date)
    macro_col <- input$macro_var
    macro_label <- names(MACRO_CHOICES)[MACRO_CHOICES == macro_col]
    point_colors <- signal_color(as.character(d$signal_category))

    p <- plot_ly() %>%
      add_segments(
        x = min(d$date), xend = max(d$date), y = 0, yend = 0,
        line = list(color = "#BBBBBB", width = 1, dash = "dot"),
        hoverinfo = "none", showlegend = FALSE
      ) %>%
      add_trace(
        data = d, x = ~date, y = ~hawk_dove_score,
        type = "scatter", mode = "markers",
        marker = list(color = point_colors, size = 10, opacity = 0.9,
                      line = list(color = "white", width = 1)),
        text = ~paste0(
          "<b>", fmt_date(date), "</b><br>",
          "Signal: ", signal_category, "<br>",
          "Score: ", round(hawk_dove_score, 3)
        ),
        hoverinfo = "text", showlegend = FALSE
      )

    macro_d <- d %>% filter(!is.na(.data[[macro_col]]))
    if (nrow(macro_d) > 0) {
      p <- p %>%
        add_trace(
          data = macro_d, x = ~date, y = ~.data[[macro_col]],
          type = "scatter", mode = "lines",
          line = list(color = COLORS$macro, width = 2, dash = "dash"),
          yaxis = "y2", hoverinfo = "text",
          text = ~paste0(macro_label, ": ", round(.data[[macro_col]], 2)),
          showlegend = FALSE
        )
    }

    p %>% layout(
      xaxis = list(title = "", showgrid = FALSE),
      yaxis = list(title = "Hawk/Dove Score", range = c(-1, 1),
                   showgrid = TRUE, gridcolor = "#EEEEEE"),
      yaxis2 = list(title = macro_label, overlaying = "y", side = "right",
                    showgrid = FALSE, color = COLORS$macro),
      plot_bgcolor = COLORS$bg, paper_bgcolor = "white",
      margin = list(t = 10, b = 40, l = 60, r = 80),
      font = list(family = "Source Sans Pro")
    )
  })

  output$plot_signal_action <- renderPlotly({
    d <- df_34() %>% filter(!is.na(signal_category), !is.na(next_policy_action))
    summary_d <- d %>% count(signal_category, next_policy_action)
    action_colors <- c(hike = COLORS$hike, hold = COLORS$hold, cut = COLORS$cut)

    plot_ly(
      summary_d,
      x = ~signal_category, y = ~n,
      color = ~next_policy_action, colors = action_colors,
      type = "bar",
      text = ~paste0("Signal: ", signal_category,
                     "<br>Next action: ", next_policy_action,
                     "<br>Count: ", n),
      hoverinfo = "text"
    ) %>%
      layout(
        barmode = "group",
        xaxis = list(title = "Signal Category"),
        yaxis = list(title = "Number of Meetings"),
        plot_bgcolor = COLORS$bg, paper_bgcolor = "white",
        font = list(family = "Source Sans Pro")
      )
  })


  output$stat_hawkish_hike <- renderUI({
    d <- df_34() %>% filter(signal_category == "Hawkish", !is.na(next_policy_action))
    pct <- if (nrow(d) > 0) round(mean(d$next_policy_action == "hike") * 100) else NA
    stat_box_ui(if (is.na(pct)) "N/A" else paste0(pct, "%"), COLORS$hawkish,
                "Hawkish signal then hike")
  })

  output$stat_dovish_cut <- renderUI({
    d <- df_34() %>% filter(signal_category == "Dovish", !is.na(next_policy_action))
    pct <- if (nrow(d) > 0) round(mean(d$next_policy_action == "cut") * 100) else NA
    stat_box_ui(if (is.na(pct)) "N/A" else paste0(pct, "%"), COLORS$dovish,
                "Dovish signal then cut")
  })

  output$stat_overall_align <- renderUI({
    d <- df_34() %>% filter(!is.na(alignment))
    pct <- if (nrow(d) > 0) round(mean(d$alignment == "Aligned") * 100) else NA
    stat_box_ui(if (is.na(pct)) "N/A" else paste0(pct, "%"), COLORS$aligned,
                "Overall aligned share")
  })

  output$table_divergence <- renderDT({
    d <- df_34b() %>%
      filter(!is.na(alignment)) %>%
      arrange(desc(divergence_score)) %>%
      transmute(
        DateSort = format(date, "%Y-%m-%d"),
        Date = fmt_date(date),
        Signal = as.character(signal_category),
        `H/D Score` = round(hawk_dove_score, 3),
        `Next Action` = as.character(next_policy_action),
        `Next Meeting` = format(next_meeting_date, "%Y-%m-%d"),
        `Next Target Change (bp)` = round(next_rate_change, 0),
        Category = alignment,
        `Div. Score` = round(divergence_score, 3),
        `Yield Window Start` = as.character(dgs2_previous_date),
        `Yield Window End` = as.character(dgs2_measurement_date),
        `2Y Announcement Window` = round(dgs2_chg, 3),
        `Yield Direction` = market_reaction_same_day,
        `Yield Pattern` = market_mediation_role,
        Note = ifelse(is.na(event_note) | event_note == "NA", "-", event_note)
      )

    datatable(
      d,
      options = list(
        pageLength = 15,
        order = list(list(match("Div. Score", names(d)) - 1L, "desc")),
        scrollX = TRUE,
        dom = "ltp",
        columnDefs = list(
          list(targets = 0, visible = FALSE),
          list(targets = 1, orderData = 0)
        )
      ),
      rownames = FALSE,
      class = "table table-sm table-hover"
    ) %>%
      formatStyle("Signal",
                  backgroundColor = styleEqual(c("Hawkish", "Neutral", "Dovish"),
                                               c("#FADBD8", "#F2F3F4", "#D6EAF8"))) %>%
      formatStyle("Yield Direction",
                  backgroundColor = styleEqual(c("Hawkish", "Neutral", "Dovish"),
                                               c("#FADBD8", "#F2F3F4", "#D6EAF8"))) %>%
      formatStyle("Category",
                  color = styleEqual(c("Diverged", "Partial", "Aligned"),
                                     c(COLORS$diverged, COLORS$partial, COLORS$aligned)),
                  fontWeight = styleEqual(c("Diverged", "Aligned"), c("bold", "bold"))) %>%
      formatStyle("Yield Pattern",
                  fontWeight = styleEqual(
                    c("Yield with text; next action hold", "Yield opposite to text", "Yield within 5 bp; next action hold"),
                    c("bold", "bold", "bold")
                  ))
  })

  output$summary_stats <- renderUI({
    d <- df_34b()
    mismatch <- d %>% filter(alignment %in% c("Partial", "Diverged"))
    n_total <- nrow(d)
    n_aligned <- sum(d$alignment == "Aligned", na.rm = TRUE)
    n_partial <- sum(d$alignment == "Partial", na.rm = TRUE)
    n_diverged <- sum(d$alignment == "Diverged", na.rm = TRUE)
    n_absorbed <- sum(mismatch$market_mediation_role == "Yield with text; next action hold", na.rm = TRUE)
    n_ignored <- sum(mismatch$market_mediation_role == "Yield within 5 bp; next action hold", na.rm = TRUE)
    n_contra <- sum(mismatch$market_mediation_role == "Yield opposite to text", na.rm = TRUE)

    layout_columns(
      col_widths = c(2, 2, 2, 2, 2, 2),
      stat_box_ui(n_total, COLORS$accent, "Total Statements"),
      stat_box_ui(n_aligned, COLORS$aligned, "Aligned"),
      stat_box_ui(paste0(n_partial, " / ", n_diverged), COLORS$partial, "Partial / Diverged"),
      stat_box_ui(n_absorbed, COLORS$aligned, "Yield With Text / Hold"),
      stat_box_ui(n_ignored, COLORS$neutral, "Small Yield Move / Hold"),
      stat_box_ui(n_contra, COLORS$diverged, "Yield Opposite Text")
    )
  })

  df_5 <- reactive({
    window_col <- input$market_window
    d <- df %>%
      filter(date >= input$date_range_5b[1],
             date <= input$date_range_5b[2],
             !is.na(.data[[window_col]]))
    if (!is.null(input$market_regime) && input$market_regime != "All regimes") {
      d <- d %>% filter(monetary_regime == input$market_regime)
    }
    d
  })

  selected_window_label <- reactive({
    names(MARKET_WINDOW_CHOICES)[MARKET_WINDOW_CHOICES == input$market_window]
  })

  output$plot_mkt_timeline <- renderPlotly({
    window_col <- input$market_window
    window_label <- selected_window_label()
    d <- df_5() %>%
      arrange(date) %>%
      mutate(
        selected_y = .data[[window_col]],
        selected_market_reaction = classify_market_window(selected_y),
        window_start = if (window_col == "dgs2_chg") dgs2_previous_date else if (window_col == "dgs2_pre5_chg") dgs2_pre5_start_date else dgs2_measurement_date,
        window_end = if (window_col == "dgs2_chg") dgs2_measurement_date else if (window_col == "dgs2_pre5_chg") dgs2_pre5_end_date else .data[[sub("_chg$", "_date", window_col)]]
      )
    validate(need(nrow(d) > 0, "No observations are available for this date, regime, and window selection."))
    bar_colors <- signal_color(as.character(d$signal_category))

    plot_ly(
      d,
      x = ~date, y = ~selected_y,
      type = "bar",
      marker = list(color = bar_colors, line = list(color = "white", width = 0.5)),
      text = ~paste0(
        "<b>", fmt_date(date), "</b><br>",
        window_label, ": ", round(selected_y, 3), " pp<br>",
        "Window: ", window_start, " to ", window_end, "<br>",
        "Model signal: ", signal_category, "<br>",
        "Market reaction: ", selected_market_reaction, "<br>",
        "Current target decision: ", policy_action, "<br>",
        "Rate change: ", round(rate_change, 0), " bp"
      ),
      hoverinfo = "text"
    ) %>%
      layout(
        xaxis = list(title = "", showgrid = FALSE),
        yaxis = list(title = paste0(window_label, " 2Y Yield Change (pp)"),
                     showgrid = TRUE, gridcolor = "#EEEEEE"),
        showlegend = FALSE, plot_bgcolor = COLORS$bg, paper_bgcolor = "white",
        font = list(family = "Source Sans Pro")
      )
  })

  output$table_agreement <- renderTable({
    window_col <- input$market_window
    d <- df_5() %>%
      mutate(selected_market_reaction = classify_market_window(.data[[window_col]])) %>%
      filter(!is.na(signal_category), !is.na(selected_market_reaction))
    validate(need(nrow(d) > 0, "No observations are available for this date, regime, and window selection."))
    lvls <- c("Hawkish", "Neutral", "Dovish")
    mat <- table(
      Model = factor(d$signal_category, levels = lvls),
      Market = factor(d$selected_market_reaction, levels = lvls)
    )
    as.data.frame.matrix(mat) %>% tibble::rownames_to_column("Model / Market")
  }, striped = TRUE, hover = TRUE, bordered = TRUE, spacing = "s", width = "100%")



}

shinyApp(ui = ui, server = server)

