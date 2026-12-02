# =============================================================================
# 01_fetch_fomc.R
# =============================================================================

library(httr)
library(rvest)
library(tidyverse)
library(lubridate)

source("preprocessing/project_setup.R")
setup_final_project()
dir.create("data", showWarnings = FALSE)

dir.create("data", showWarnings = FALSE)

# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
fomc_dates <- c(
  # 2015
  "20150128", "20150318", "20150429", "20150617",
  "20150729", "20150917", "20151028", "20151216",
  # 2016
  "20160127", "20160316", "20160427", "20160615",
  "20160727", "20160921", "20161102", "20161214",
  # 2017
  "20170201", "20170315", "20170503", "20170614",
  "20170726", "20170920", "20171101", "20171213",
  # 2018
  "20180131", "20180321", "20180502", "20180613",
  "20180801", "20180926", "20181108", "20181219",
  # 2019
  "20190130", "20190320", "20190501", "20190619",
  "20190731", "20190918", "20191030", "20191211",
  # 2020
  "20200129", "20200303", "20200315", "20200429",
  "20200610", "20200729", "20200916", "20201105", "20201216",
  # 2021
  "20210127", "20210317", "20210428", "20210616",
  "20210728", "20210922", "20211103", "20211215",
  # 2022
  "20220126", "20220316", "20220504", "20220615",
  "20220727", "20220921", "20221102", "20221214",
  # 2023
  "20230201", "20230322", "20230503", "20230614",
  "20230726", "20230920", "20231101", "20231213",
  # 2024
  "20240131", "20240320", "20240501", "20240612",
  "20240731", "20240918", "20241107", "20241218",
  # 2025
  "20250129", "20250319", "20250507", "20250618"
)

# -----------------------------------------------------------------------------
#   https://www.federalreserve.gov/newsevents/pressreleases/monetary{DATE}a.htm
# -----------------------------------------------------------------------------
scrape_fomc_statement <- function(date_str) {
  url <- paste0(
    "https://www.federalreserve.gov/newsevents/pressreleases/monetary",
    date_str, "a.htm"
  )
  
  message(paste("Fetching:", date_str, "->", url))
  
  result <- tryCatch({
    resp <- GET(url, timeout(30), user_agent("Mozilla/5.0 (R project)"))
    
    if (status_code(resp) != 200) {
      message(paste("  HTTP", status_code(resp), "- skipping"))
      return(NULL)
    }
    
    page <- content(resp, "text", encoding = "UTF-8") %>% read_html()
    
    text_nodes <- page %>%
      html_nodes(".col-xs-12 p, article p, .panel p") %>%
      html_text(trim = TRUE)
    
    text_clean <- text_nodes %>%
      .[nchar(.) > 50] %>%            # \u53ea\u4fdd\u7559\u6709\u5b9e\u8d28\u5185\u5bb9\u7684\u6bb5\u843d
      .[!str_detect(., "^Last Update")] %>%
      .[!str_detect(., "^Home|^About|^News")] %>%
      paste(collapse = " ")
    
    if (nchar(text_clean) < 200) {
      message("  Text too short, skipping")
      return(NULL)
    }
    
    tibble(
      date      = as.Date(date_str, format = "%Y%m%d"),
      event_type = "statement",
      speaker   = "FOMC",
      url       = url,
      text      = text_clean,
      n_chars   = nchar(text_clean)
    )
    
  }, error = function(e) {
    message(paste("  Error:", e$message))
    NULL
  })
  
  Sys.sleep(runif(1, 0.5, 1.5))
  
  return(result)
}

# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
cat("=== \u5f00\u59cb\u6293\u53d6FOMC\u58f0\u660e ===\n")
cat(paste("\u5171", length(fomc_dates), "\u6b21\u4f1a\u8bae\n\n"))

statements_list <- map(fomc_dates, scrape_fomc_statement)

statements <- statements_list %>%
  compact() %>%         # \u53bb\u6389NULL
  bind_rows()

cat(paste("\n\u6210\u529f\u6293\u53d6:", nrow(statements), "\u6761\u8bb0\u5f55\n"))
cat(paste("\u5931\u8d25/\u8df3\u8fc7:", length(fomc_dates) - nrow(statements), "\u6761\n"))

# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
if (nrow(statements) != length(fomc_dates)) stop("Incomplete FOMC download; retry before continuing.")
write_csv(statements, "data/fomc_statements.csv")
cat("\n\u4fdd\u5b58\u81f3: data/fomc_statements.csv\n")

cat("\n--- \u6570\u636e\u9884\u89c8 ---\n")
print(statements %>% select(date, event_type, n_chars) %>% head(10))
cat(paste("\n\u65f6\u95f4\u8303\u56f4:", min(statements$date), "\u81f3", max(statements$date), "\n"))
