# Temporal and spatial external validation against baseline models.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(glmmTMB)
})

dt <- readRDS(file.path(out_dir, "analysis_dataset.rds"))
setorder(dt, country, t)

error_metrics <- function(obs, pred) {
  list(MAE = mean(abs(obs - pred)),
       RMSE = sqrt(mean((obs - pred)^2)),
       bias = mean(pred - obs))
}

# ------------------------------------------------------------------
# 1. Temporal external validation: train through 2017, forecast 2018-19.
# ------------------------------------------------------------------
train <- dt[t <= 3]
test <- dt[t >= 4]

fit_trend <- glmmTMB(
  cbind(n_resistant, n_tested - n_resistant) ~ (1 + t | country),
  data = train, family = betabinomial(link = "logit"))
fit_ar <- glmmTMB(
  cbind(n_resistant, n_tested - n_resistant) ~ logit_lag1 + t + (1 | country),
  data = train[!is.na(logit_lag1)], family = betabinomial(link = "logit"))

pred_rows <- list()
last_2017 <- dt[t == 3, .(country, logit_2017 = logit_emp)]
for (tt in 4:5) {
  nd <- dt[t == tt, .(country, t)]
  nd[, p_trend := predict(fit_trend, newdata = cbind(nd, country = country),
                          type = "response")]
  if (tt == 4) {
    nd[, lag_for_ar := last_2017$logit_2017[match(country, last_2017$country)]]
  } else {
    prior <- pred_rows[[as.character(tt - 1)]]
    nd[, lag_for_ar := logit(prior$p_ar[match(country, prior$country)])]
  }
  nd[, p_ar := predict(fit_ar,
    newdata = data.frame(logit_lag1 = nd$lag_for_ar, t = nd$t,
                         country = nd$country),
    type = "response")]
  pred_rows[[as.character(tt)]] <- nd
}
forecast <- rbindlist(pred_rows)
forecast <- merge(forecast, test[, .(country, t, p_obs = p_emp)],
                  by = c("country", "t"))
forecast[, p_naive := dt[t == 3]$p_emp[match(country, dt[t == 3]$country)]]

temporal <- rbindlist(lapply(c("p_naive", "p_trend", "p_ar"), function(m) {
  em <- error_metrics(forecast$p_obs, forecast[[m]])
  data.table(model = sub("p_", "", m), as.data.table(em))
}))

# ------------------------------------------------------------------
# 2. Leave-one-country-out spatial external validation.
# ------------------------------------------------------------------
loco <- rbindlist(lapply(unique(dt$country), function(held) {
  tr <- dt[country != held]
  te <- dt[country == held]
  fit <- glmmTMB(
    cbind(n_resistant, n_tested - n_resistant) ~ (1 + t | country),
    data = tr, family = betabinomial(link = "logit"))
  te[, p_pred := predict(fit, newdata = te,
                         type = "response", allow.new.levels = TRUE)]
  te[, p_naive := mean(tr$p_emp)]
  te
}))

spatial <- rbindlist(lapply(c("p_naive", "p_pred"), function(m) {
  em <- error_metrics(loco$p_emp, loco[[m]])
  data.table(model = if (m == "p_pred") "trend_loco" else "global_mean",
             as.data.table(em))
}))

fwrite(temporal, file.path(out_dir, "validation_temporal.csv"))
fwrite(spatial, file.path(out_dir, "validation_spatial.csv"))
fwrite(forecast, file.path(out_dir, "forecast_predictions.csv"))
cat("Temporal external validation (proportion scale):\n"); print(temporal)
cat("Spatial external validation:\n"); print(spatial)
