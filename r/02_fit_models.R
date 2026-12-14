# Fit candidate models for country-year 3GC-R prediction.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(glmmTMB)
})

dt <- readRDS(file.path(out_dir, "analysis_dataset.rds"))

# Country-specific logit-linear trend with a beta-binomial variance.
m_trend <- glmmTMB(
  cbind(n_resistant, n_tested - n_resistant) ~ (1 + t | country),
  data = dt, family = betabinomial(link = "logit"))

# Dynamic specification with an autoregressive term on the previous proportion.
ar_dt <- dt[!is.na(logit_lag1)]
m_ar <- glmmTMB(
  cbind(n_resistant, n_tested - n_resistant) ~ logit_lag1 + t + (1 | country),
  data = ar_dt, family = betabinomial(link = "logit"))

# Static hierarchical shrinkage model as a simpler comparator.
m_static <- glmmTMB(
  cbind(n_resistant, n_tested - n_resistant) ~ (1 | country),
  data = dt, family = betabinomial(link = "logit"))

models <- list(trend = m_trend, ar = m_ar, static = m_static)
saveRDS(models, file.path(out_dir, "fitted_models.rds"))

ic <- data.table(
  model = names(models),
  AIC = sapply(models, AIC),
  converged = sapply(models, function(m) m$sdr$pdHess)
)
print(ic)
cat("autoregressive coefficient:",
    round(unname(fixef(m_ar)$cond["logit_lag1"]), 3), "\n")
