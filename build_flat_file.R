# build_flat_file.R
# Stack every vintage of ABS 6202.0 Table 1 in data/abs_6202001/ into one long table,
# written as Parquet (compact, fast) and gzipped CSV: data/abs_6202001_vintages.{parquet,csv.gz}
#
# Columns:
#   vintage    the release, named by its latest month of data (as the ABS and the filenames do),
#              e.g. the October 2026 release (published mid-November) is 2026-10-01
#   date       observation month
#   series, series_id, series_type, unit, value
#
# Load it with:  arrow::read_parquet("data/abs_6202001_vintages.parquet")
# Or query without loading everything:
#   arrow::open_dataset("data/abs_6202001_vintages.parquet") |>
#     dplyr::filter(series_id == "A84423050A") |> dplyr::collect()

required <- c("readabs", "dplyr", "stringr", "lubridate", "arrow")
to_install <- setdiff(required, rownames(installed.packages()))
if (length(to_install)) install.packages(to_install, repos = "https://cloud.r-project.org")
invisible(lapply(required, library, character.only = TRUE))

DATA_DIR <- "data/abs_6202001"
OUT_FILE <- "data/abs_6202001_vintages.parquet"
OUT_CSV  <- "data/abs_6202001_vintages.csv.gz"

# "6202001_2026_oct" -> 2026-10-01
parse_vintage <- function(x) {
  m <- str_match(tolower(x), "(\\d{4})_([a-z]{3})")
  as.Date(sprintf("%s-%02d-01", m[, 2], match(m[, 3], tolower(month.abb))))
}

raw <- read_abs_local(path = DATA_DIR)

vintages <- raw %>%
  filter(!is.na(value)) %>%
  transmute(
    vintage     = parse_vintage(table_no),
    date,
    series      = str_squish(series),
    series_id,
    series_type,
    unit,
    value
  ) %>%
  arrange(vintage, series_id, date)

# sanity check: each file's latest observation should be the month in its filename
mismatch <- vintages %>%
  group_by(vintage) %>%
  summarise(last_obs = max(date), .groups = "drop") %>%
  filter(last_obs != vintage)
if (nrow(mismatch)) {
  warning("Files whose latest observation differs from the month in their name:")
  print(mismatch)
}

write_parquet(vintages, OUT_FILE, compression = "zstd")
csv_out <- CompressedOutputStream$create(OUT_CSV, codec = "gzip")
write_csv_arrow(vintages, csv_out)
csv_out$close()

# tell the GitHub Actions workflow which release this is
if (nzchar(Sys.getenv("GITHUB_OUTPUT"))) {
  latest <- max(vintages$vintage)
  cat(sprintf("vintage=%s\nvintage_label=%s\n", format(latest, "%Y-%m"), format(latest, "%B %Y")),
      file = Sys.getenv("GITHUB_OUTPUT"), append = TRUE)
}

cat(sprintf("%s rows, %d vintages (%s to %s)\n",
            format(nrow(vintages), big.mark = ","), n_distinct(vintages$vintage),
            format(min(vintages$vintage), "%b-%Y"), format(max(vintages$vintage), "%b-%Y")))
for (f in c(OUT_FILE, OUT_CSV)) cat(sprintf("Wrote %s (%.1f MB)\n", f, file.size(f) / 1e6))
