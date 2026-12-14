# Prepare the extended 2012-2019 country-year dataset (eight annual waves).
source("r/00_paths.R")
suppressPackageStartupMessages(library(data.table))

# Keep the extended analysis in a separate output directory so the original
# six-year results remain reproducible.
ext_out <- file.path(dirname(out_dir), "r_output_extended")
if (!dir.exists(ext_out)) dir.create(ext_out, recursive = TRUE)

panel <- fread(file.path(data_dir, "earsnet_3gc_panel_extended.csv"))
panel[, p_obs := pct_resistant / 100]
panel[, n_resistant := round(n_tested * p_obs)]
panel[, p_emp := n_resistant / n_tested]
setorder(panel, country, year)
panel[, t := year - min(year)]
panel[, p_lag1 := shift(p_emp), by = country]
panel[, logit_lag1 := logit(p_lag1)]
panel[, logit_emp := logit(p_emp)]

fwrite(panel, file.path(ext_out, "analysis_dataset_extended.csv"))
saveRDS(panel, file.path(ext_out, "analysis_dataset_extended.rds"))

cat("countries:", uniqueN(panel$country),
    "years:", paste(range(panel$year), collapse = "-"),
    "rows:", nrow(panel), "\n")
cat("total isolates:", format(sum(panel$n_tested), big.mark = ","),
    "resistant:", format(sum(panel$n_resistant), big.mark = ","), "\n")
