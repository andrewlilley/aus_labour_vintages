# Australian Labour Force vintages

Every monthly release ("vintage") of the ABS *Labour Force, Australia* Table 1 (cat. 6202.0) since August 2009, stacked into one long table so you can see how each month's figures, such as the unemployment rate, were revised over time.

A GitHub Action checks the ABS once a day at 11:45am Sydney time, from the 15th to the 25th of each month. When a new release appears, it adds the file to `data/abs_6202001/` and publishes rebuilt data files as a GitHub Release.

## Download

| File | Link |
|---|---|
| Parquet (recommended) | [abs_6202001_vintages.parquet](https://github.com/andrewlilley/aus_labour_vintages/releases/latest/download/abs_6202001_vintages.parquet) |
| Gzipped CSV | [abs_6202001_vintages.csv.gz](https://github.com/andrewlilley/aus_labour_vintages/releases/latest/download/abs_6202001_vintages.csv.gz) |

These links always point to the latest release. Earlier builds are under [Releases](https://github.com/andrewlilley/aus_labour_vintages/releases).

The CSV has about 8.5 million rows, more than Excel can open. Use R, Python, Stata or similar.

```r
# R
v <- arrow::read_parquet("https://github.com/andrewlilley/aus_labour_vintages/releases/latest/download/abs_6202001_vintages.parquet")
# or
v <- readr::read_csv("https://github.com/andrewlilley/aus_labour_vintages/releases/latest/download/abs_6202001_vintages.csv.gz")
```

```python
# Python
import pandas as pd
v = pd.read_parquet("https://github.com/andrewlilley/aus_labour_vintages/releases/latest/download/abs_6202001_vintages.parquet")
```

## Columns

| Column | Meaning |
|---|---|
| `vintage` | Which release the row comes from, named by its latest month of data, as the ABS does. The October 2026 release (published mid-November) is `2026-10-01`. |
| `date` | Month the observation refers to. |
| `series`, `series_id` | ABS series name and ID. For example, the seasonally adjusted unemployment rate is `A84423050A`. Older releases (Table 02 format) use different IDs, such as `A181525X`. |
| `series_type` | Original, Seasonally Adjusted or Trend. |
| `unit` | Unit of measure. |
| `value` | Value of the series. |

## Repo contents

- `downloader.R`: fetches any release missing from `data/abs_6202001/`.
- `build_flat_file.R`: builds the Parquet and gzipped CSV from the raw files.
- `data/abs_6202001/`: the original ABS spreadsheets.

## Source and licence

Source: Australian Bureau of Statistics, *Labour Force, Australia*. ABS data is licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
