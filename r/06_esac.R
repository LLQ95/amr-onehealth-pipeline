# Parse ESAC-Net downloadable tables into total community J01 consumption.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(readxl)
})

xlsx_path <- file.path(dirname(data_dir), "covariates", "esac_2022.xlsx")
community_sheets <- paste0("D", 1:7, "_",
                           c("J01A", "J01C", "J01D", "J01E", "J01F",
                             "J01M", "J01X"), "_AC")

read_sheet <- function(sheet) {
  raw <- as.data.table(read_excel(xlsx_path, sheet = sheet, col_names = FALSE))
  hdr <- which(sapply(raw[[1]], function(z) identical(z, "Country name")))[1]
  header_cells <- unlist(raw[hdr, -1])
  years <- suppressWarnings(as.integer(header_cells))
  year_cols <- which(years >= 2000 & years <= 2100)
  year_vals <- years[year_cols]

  out <- list()
  for (r in (hdr + 1):nrow(raw)) {
    country <- raw[[1]][r]
    if (length(country) != 1 || !is.character(country) || !nzchar(trimws(country)))
      next
    if (grepl("EU/EEA", country)) next
    for (k in seq_along(year_cols)) {
      cell <- raw[[year_cols[k] + 1]][r]
      val <- suppressWarnings(as.numeric(cell))
      if (length(val) == 1 && !is.na(val)) {
        out[[length(out) + 1]] <- data.table(
          country = trimws(country), year = year_vals[k], did = val)
      }
    }
  }
  rbindlist(out)
}

esac <- rbindlist(lapply(community_sheets, read_sheet))
total <- esac[, .(community_j01_did = sum(did)), by = .(country, year)]
setorder(total, country, year)
fwrite(total, file.path(out_dir, "esac_community_j01.csv"))
cat("community J01 rows:", nrow(total),
    "countries:", uniqueN(total$country),
    "years:", paste(range(total$year), collapse = "-"), "\n")
