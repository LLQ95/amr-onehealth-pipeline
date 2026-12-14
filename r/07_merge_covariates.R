# Merge cross-sector covariates into the country-year analysis dataset.
source("r/00_paths.R")
suppressPackageStartupMessages(library(data.table))

dt <- readRDS(file.path(out_dir, "analysis_dataset.rds"))
esac <- fread(file.path(out_dir, "esac_community_j01.csv"))

setorder(dt, country, year)
setorder(esac, country, year)
esac[, did_lag1 := shift(community_j01_did), by = country]

enh <- merge(dt, esac[, .(country, year, community_j01_did, did_lag1)],
             by = c("country", "year"), all.x = TRUE)

matched <- enh[!is.na(community_j01_did), .N]
lag_matched <- enh[!is.na(did_lag1), .N]
cat("cells with current-year consumption:", matched, "of", nrow(enh), "\n")
cat("cells with lagged consumption:", lag_matched, "\n")
unmatched <- unique(enh[is.na(community_j01_did)]$country)
if (length(unmatched)) cat("unmatched countries:", paste(unmatched, collapse = ", "), "\n")

saveRDS(enh, file.path(out_dir, "analysis_dataset_enh.rds"))
fwrite(enh, file.path(out_dir, "analysis_dataset_enh.csv"))
