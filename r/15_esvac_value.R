# Test whether ESVAC veterinary sales add one-step predictive value.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(glmmTMB)
})
ext_out <- file.path(dirname(out_dir), "r_output_extended")
dt <- readRDS(file.path(ext_out, "analysis_dataset_extended.rds"))
esvac <- fread(file.path(data_dir, "esvac_mg_pcu.csv"))
setorder(esvac, country, year)
esvac[, esvac_lag := shift(mg_pcu), by = country]

dt <- merge(dt, esvac[, .(country, year, esvac_lag)],
            by = c("country", "year"), all.x = TRUE)
setorder(dt, country, t)
cat("country-year cells with a lagged ESVAC value:",
    dt[, sum(!is.na(esvac_lag))], "of", nrow(dt), "\n")

pred_rows <- list()
coef_rows <- list()
for (origin in 3:6) {
  train <- dt[t <= origin]
  fill <- train[, median(esvac_lag, na.rm = TRUE)]
  train[is.na(esvac_lag), esvac_lag := fill]
  esd <- train[, sd(esvac_lag)]
  train[, esvac_z := (esvac_lag - mean(esvac_lag)) / esd]

  m_ar <- glmmTMB(
    cbind(n_resistant, n_tested - n_resistant) ~ logit_lag1 + t + (1 | country),
    data = train[!is.na(logit_lag1)], family = betabinomial(link = "logit"))
  m_esv <- glmmTMB(
    cbind(n_resistant, n_tested - n_resistant) ~
      logit_lag1 + t + esvac_z + (1 | country),
    data = train[!is.na(logit_lag1)], family = betabinomial(link = "logit"))

  target <- origin + 1
  nd <- dt[t == target]
  nd[, esvac_lag := fifelse(is.na(esvac_lag), fill, esvac_lag)]
  nd[, esvac_z := (esvac_lag - mean(train$esvac_lag)) / esd]
  nd[, logit_lag1 := dt[t == origin]$logit_emp[match(country,
      dt[t == origin]$country)]]
  nd[, p_ar := predict(m_ar, newdata = nd, type = "response")]
  nd[, p_esv := predict(m_esv, newdata = nd, type = "response")]
  nd[, p_naive := dt[t == origin]$p_emp[match(country,
      dt[t == origin]$country)]]
  pred_rows[[as.character(origin)]] <- nd
  coef_rows[[as.character(origin)]] <-
    data.table(origin = origin,
               esvac_coef = unname(fixef(m_esv)$cond["esvac_z"]))
}

pred <- rbindlist(pred_rows)
coefs <- rbindlist(coef_rows)

metrics <- rbindlist(lapply(c("p_naive", "p_ar", "p_esv"), function(m) {
  data.table(model = sub("p_", "", m),
             MAE = pred[, mean(abs(get(m) - p_obs))],
             RMSE = pred[, sqrt(mean((get(m) - p_obs)^2))])
}))
fwrite(metrics, file.path(ext_out, "esvac_incremental_value.csv"))
fwrite(coefs, file.path(ext_out, "esvac_coefficients.csv"))
print(metrics)
print(coefs)
