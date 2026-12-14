# Fit candidate models on the extended eight-year panel.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(glmmTMB)
})
ext_out <- file.path(dirname(out_dir), "r_output_extended")
dt <- readRDS(file.path(ext_out, "analysis_dataset_extended.rds"))

m_trend <- glmmTMB(
  cbind(n_resistant, n_tested - n_resistant) ~ (1 + t | country),
  data = dt, family = betabinomial(link = "logit"))

ar_dt <- dt[!is.na(logit_lag1)]
m_ar <- glmmTMB(
  cbind(n_resistant, n_tested - n_resistant) ~ logit_lag1 + t + (1 | country),
  data = ar_dt, family = betabinomial(link = "logit"))

m_static <- glmmTMB(
  cbind(n_resistant, n_tested - n_resistant) ~ (1 | country),
  data = dt, family = betabinomial(link = "logit"))

models <- list(trend = m_trend, ar = m_ar, static = m_static)
saveRDS(models, file.path(ext_out, "fitted_models_extended.rds"))

ic <- data.table(
  model = names(models),
  AIC = sapply(models, AIC),
  converged = sapply(models, function(m) m$sdr$pdHess)
)
fwrite(ic, file.path(ext_out, "model_aic_extended.csv"))
print(ic)
cat("autoregressive coefficient:",
    round(unname(fixef(m_ar)$cond["logit_lag1"]), 3), "\n")
