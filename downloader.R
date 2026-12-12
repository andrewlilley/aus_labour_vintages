# downloader.R
# Download every vintage of ABS Labour Force Table 1 (cat. 6202.0, Table 1) into
# data/abs_6202001/, named 6202001_yyyy_mmm.xls(x) by the latest month in the release.
# Only months not already in the folder are fetched, so it is cheap to run daily.
# Run from the repo root: Rscript downloader.R

# ------------------------------ Dependencies ----------------------------------
required <- c("httr2", "rvest", "xml2", "dplyr", "purrr", "stringr", "lubridate", "tibble")
to_install <- setdiff(required, rownames(installed.packages()))
if (length(to_install)) install.packages(to_install, repos = "https://cloud.r-project.org")
suppressPackageStartupMessages(invisible(lapply(required, library, character.only = TRUE)))

# ------------------------------- Config ---------------------------------------
START_DATE       <- as.Date("2009-08-01")
MID_DATE         <- as.Date("2015-07-01")
BREAK_DATE_START <- as.Date("2018-08-01")
BREAK_DATE_END   <- as.Date("2018-11-01")
NEW_FORMAT_START <- as.Date("2019-12-01")  # inclusive threshold for new site
OUT_DIR     <- "data/abs_6202001"
UA_STRING   <- "Barrenjoey/abs-6202001 (contact: andrew.lilley@barrenjoey.com)"
TIMEOUT_SEC <- 60
GAP_SECONDS <- 3

# --------------------------- URL Constructors ---------------------------------
make_format_old <- function(date) {
  paste0("https://www.abs.gov.au/AUSSTATS/abs@.nsf/DetailsPage/6202.0",
         format(date, "%b"), "%20", format(date, "%Y"), "?OpenDocument")
}

make_format_old_full_month <- function(date) {
  paste0("https://www.abs.gov.au/AUSSTATS/abs@.nsf/DetailsPage/6202.0",
         format(date, "%B"), "%20", format(date, "%Y"), "?OpenDocument")
}

make_format_new <- function(date) {
  paste0("https://www.abs.gov.au/statistics/labour/employment-and-unemployment/labour-force-australia/",
         str_to_lower(format(date, "%b")), "-", format(date, "%Y"))
}

release_page <- function(month) {
  if (month >= BREAK_DATE_START && month <= BREAK_DATE_END) make_format_old_full_month(month)
  else if (month < NEW_FORMAT_START) make_format_old(month)
  else make_format_new(month)
}

# Legacy pages: scrape the Excel links. Table 1 is the 2nd link before Jul-2015, the 1st after.
legacy_links <- function(page_url, which_link) {
  links <- request(page_url) |>
    req_user_agent(UA_STRING) |>
    req_timeout(TIMEOUT_SEC) |>
    req_perform() |>
    resp_body_html() |>
    html_elements("a") |>
    html_attr("href") |>
    str_subset("\\.xls(x)?")
  if (length(links) < which_link) stop("Too few Excel links on ", page_url)
  paste0("https://www.abs.gov.au", links[which_link])
}

# Candidate file URLs for a month, tried in order.
# The ABS renamed Table 1 from 6202001.xlsx to 62020001.xlsx in 2026.
candidate_urls <- function(month) {
  page <- release_page(month)
  if (month >= NEW_FORMAT_START) {
    paste0(page, c("/62020001.xlsx", "/6202001.xlsx"))
  } else {
    possibly(legacy_links, otherwise = character())(page, if (month < MID_DATE) 2 else 1)
  }
}

# ------------------------------ Download --------------------------------------
# A real Excel file starts with "PK" (xlsx) or the OLE2 signature (xls); anything else is an error page.
is_excel <- function(path) {
  sig <- readBin(path, "raw", 4)
  identical(sig[1:2], as.raw(c(0x50, 0x4B))) || identical(sig, as.raw(c(0xD0, 0xCF, 0x11, 0xE0)))
}

# Returns the saved path, or the HTTP status of the last attempt ("404" = not published yet).
download_month <- function(month) {
  status <- "no candidate URL"
  for (u in candidate_urls(month)) {
    ext  <- if (grepl("\\.xlsx", u, ignore.case = TRUE)) "xlsx" else "xls"
    dest <- file.path(OUT_DIR, paste0("6202001_", format(month, "%Y_"), tolower(format(month, "%b")), ".", ext))
    tmp  <- tempfile(fileext = paste0(".", ext))
    resp <- tryCatch(
      request(u) |>
        req_user_agent(UA_STRING) |>
        req_headers(Referer = release_page(month)) |>
        req_timeout(TIMEOUT_SEC) |>
        req_retry(max_tries = 3, is_transient = \(r) resp_status(r) %in% c(429, 500, 502, 503, 504)) |>
        req_error(is_error = \(r) FALSE) |>
        req_perform(path = tmp),
      error = function(e) NULL
    )
    status <- if (is.null(resp)) "network error" else as.character(resp_status(resp))
    if (status == "200" && file.size(tmp) > 0 && is_excel(tmp)) {
      file.copy(tmp, dest)
      unlink(tmp)
      return(list(path = dest, status = status))
    }
    unlink(tmp)
  }
  list(path = NA_character_, status = status)
}

dir.create(OUT_DIR, showWarnings = FALSE, recursive = TRUE)

all_months <- seq.Date(START_DATE, floor_date(Sys.Date(), "month"), by = "1 month")
have <- parse_date_time(str_match(list.files(OUT_DIR, "^6202001_\\d{4}_[a-z]{3}\\.xlsx?$"),
                                  "(\\d{4}_[a-z]{3})")[, 2], "Y_b")
missing <- all_months[!all_months %in% as.Date(have)]

cat(sprintf("%d of %d months already downloaded; checking %d\n",
            length(all_months) - length(missing), length(all_months), length(missing)))

blocked <- character()
for (i in seq_along(missing)) {
  m <- missing[i]
  got <- download_month(m)
  cat(sprintf("  %s: %s\n", format(m, "%b-%Y"),
              if (is.na(got$path)) paste0("not available (HTTP ", got$status, ")") else paste("saved", got$path)))
  if (is.na(got$path) && got$status != "404") blocked <- c(blocked, format(m, "%b-%Y"))
  if (i < length(missing)) Sys.sleep(GAP_SECONDS)
}

# 404 just means the release isn't out yet; anything else (403, 5xx, network) means the ABS
# refused or failed, so exit with an error to make the GitHub Action fail and send a notification.
if (length(blocked)) stop("ABS did not return a file or a 404 for: ", paste(blocked, collapse = ", "))
