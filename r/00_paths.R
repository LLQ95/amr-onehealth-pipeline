# Shared paths and helpers for the digital One Health early-warning analysis.
# Data locations are resolved from environment variables, with sensible
# relative defaults. Set AMR_DATA_DIR and AMR_OUT_DIR when running elsewhere.

data_dir <- Sys.getenv("AMR_DATA_DIR", unset = "earsnet/extract")
out_dir <- Sys.getenv("AMR_OUT_DIR", unset = "earsnet/r_output")
if (!dir.exists(out_dir)) dir.create(out_dir, recursive = TRUE)

logit <- function(p) log(p / (1 - p))
inv_logit <- function(x) 1 / (1 + exp(-x))
