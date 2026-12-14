# Prepare the country-year analysis dataset from the EARS-Net panel.
source("r/00_paths.R")
suppressPackageStartupMessages(library(data.table))

panel <- fread(file.path(data_dir, "earsnet_3gc_panel.csv"))
panel <- panel[is_aggregate == FALSE]
panel[, p_obs := pct_resistant / 100]
panel[, n_resistant := round(n_tested * p_obs)]
panel[, p_emp := n_resistant / n_tested]
setorder(panel, country, year)
panel[, t := year - min(year)]
panel[, p_lag1 := shift(p_emp), by = country]
panel[, logit_lag1 := logit(p_lag1)]
panel[, logit_emp := logit(p_emp)]

fwrite(panel, file.path(out_dir, "analysis_dataset.csv"))
saveRDS(panel, file.path(out_dir, "analysis_dataset.rds"))

cat("countries:", uniqueN(panel$country),
    "years:", paste(range(panel$year), collapse = "-"),
    "rows:", nrow(panel), "\n")
cat("total isolates:", format(sum(panel$n_tested), big.mark = ","),
    "resistant:", format(sum(panel$n_resistant), big.mark = ","), "\n")
